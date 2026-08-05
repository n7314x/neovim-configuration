-- RunP: direct C++ and CMake project runners for Neovim 0.11+
--
-- Loaded and configured by plugin/runp.lua.

local M = {}
local uv = vim.uv

local defaults = {
  compiler = "g++",
  cpp_standard = "c++20",

  cmake = "cmake",
  cmake_build_dir = "build",
  cmake_target = nil,
  cmake_configure_args = {},
  cmake_build_args = {},

  compiler_flags = {
    "-Wall",
    "-Wextra",
    "-Wpedantic",
    "-O0",
    "-g",
    "-fdiagnostics-color=always",
  },

  -- Put library flags after the source files. Examples:
  -- linker_flags = { "-pthread", "-lsfml-graphics", "-lsfml-window" },
  linker_flags = {},

  -- Paths may be absolute or relative to the detected project root.
  extra_include_dirs = {},
  extra_sources = {},
  program_args = {},
  env = {},

  root_markers = {
    ".runp-root",
    "CMakeLists.txt",
    "Makefile",
    "compile_commands.json",
    ".git",
  },

  source_extensions = { "cpp", "cc", "cxx", "c++" },
  header_extensions = { "h", "hh", "hpp", "hxx", "inl" },

  -- These directories are skipped completely.
  ignored_dirs = {
    ".git",
    ".hg",
    ".svn",
    ".cache",
    ".idea",
    ".vscode",
    "build",
    "out",
    "dist",
    "bin",
    "obj",
    "node_modules",
    "coverage",
  },

  -- Headers are still discovered here, but C++ sources are not compiled.
  -- This prevents common multiple-main and vendored-source errors.
  source_excluded_dirs = {
    "test",
    "tests",
    "example",
    "examples",
    "benchmark",
    "benchmarks",
    "vendor",
    "third_party",
    "external",
  },

  -- Lua patterns matched against project-relative source paths.
  excluded_source_patterns = {},

  save_before_run = true,
  terminal_width = 0.42,
  minimum_terminal_width = 42,
  start_in_terminal = true,

  keys = {
    toggle = "<F6>",
    focus_code = "<A-n>",
    focus_terminal = "<A-t>",
    terminal_normal = "<Esc><Esc>",
  },
}

local config = vim.deepcopy(defaults)

local state = {
  source_win = nil,
  terminal_win = nil,
  terminal_buf = nil,
  job_id = nil,
  root = nil,
}

local list_config_keys = {
  "compiler_flags",
  "linker_flags",
  "cmake_configure_args",
  "cmake_build_args",
  "extra_include_dirs",
  "extra_sources",
  "program_args",
  "root_markers",
  "source_extensions",
  "header_extensions",
  "ignored_dirs",
  "source_excluded_dirs",
  "excluded_source_patterns",
}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "RunP" })
end

local function merge_config(options)
  options = options or {}
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(defaults), options)

  -- vim.tbl_deep_extend merges numeric indexes. Lists should be replaced.
  for _, key in ipairs(list_config_keys) do
    if options[key] ~= nil then
      merged[key] = vim.deepcopy(options[key])
    end
  end

  return merged
end

local function to_lookup(values)
  local lookup = {}
  for _, value in ipairs(values) do
    lookup[value:lower()] = true
  end
  return lookup
end

local function is_valid_window(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function is_valid_buffer(buf)
  return buf ~= nil and vim.api.nvim_buf_is_valid(buf)
end

local function window_is_in_current_tab(win)
  return is_valid_window(win)
    and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
end

local function path_is_inside(path, root)
  path = vim.fs.normalize(path)
  root = vim.fs.normalize(root):gsub("[\\/]+$", "")

  if vim.fn.has("win32") == 1 then
    path = path:lower()
    root = root:lower()
  end

  if path == root then
    return true
  end

  local next_character = path:sub(#root + 1, #root + 1)
  return path:sub(1, #root) == root
    and (next_character == "/" or next_character == "\\")
end

local function path_is_absolute(path)
  local normalized = vim.fs.normalize(path)
  return normalized:sub(1, 1) == "/"
    or normalized:match("^%a:[/\\]") ~= nil
    or normalized:match("^[/\\][/\\]") ~= nil
end

local function resolve_path(root, path)
  if path_is_absolute(path) then
    return vim.fs.normalize(path)
  end
  return vim.fs.normalize(vim.fs.joinpath(root, path))
end

local function detect_project_root()
  local current_buf = vim.api.nvim_get_current_buf()

  if current_buf == state.terminal_buf and state.root then
    return state.root
  end

  local name = vim.api.nvim_buf_get_name(current_buf)
  local start = name ~= "" and name or vim.fn.getcwd()
  local root = vim.fs.root(start, config.root_markers)

  return vim.fs.normalize(root or vim.fn.getcwd())
end

local function detect_cmake_project_root()
  local current_buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(current_buf)
  local start = current_buf == state.terminal_buf and state.root
    or (name ~= "" and name or vim.fn.getcwd())
  local stat = uv.fs_stat(start)
  if start == name and name ~= "" and (not stat or stat.type ~= "directory") then
    start = vim.fs.dirname(start)
  end

  local matches = vim.fs.find("CMakeLists.txt", {
    path = start,
    upward = true,
    type = "file",
    limit = math.huge,
  })

  if #matches == 0 then
    return nil
  end

  local nearest = vim.fs.normalize(vim.fs.dirname(matches[1]))
  local boundary = vim.fs.root(start, { ".runp-root", ".git" })
  if not boundary then
    return nearest
  end

  boundary = vim.fs.normalize(boundary)
  local root = nearest
  for _, cmake_file in ipairs(matches) do
    local candidate = vim.fs.normalize(vim.fs.dirname(cmake_file))
    if not path_is_inside(candidate, boundary) then
      break
    end
    root = candidate
  end

  return root
end

local function save_project_buffers(root)
  if not config.save_before_run then
    return true
  end

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf)
      and vim.bo[buf].buftype == ""
      and vim.bo[buf].modified
    then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" and path_is_inside(name, root) then
        local ok, error_message = pcall(vim.api.nvim_buf_call, buf, function()
          vim.cmd("silent write")
        end)

        if not ok then
          notify("Could not save " .. name .. ": " .. tostring(error_message), vim.log.levels.ERROR)
          return false
        end
      end
    end
  end

  return true
end

local function matches_any_pattern(path, patterns)
  for _, pattern in ipairs(patterns) do
    if path:match(pattern) then
      return true
    end
  end
  return false
end

local function scan_project(root)
  local source_extensions = to_lookup(config.source_extensions)
  local header_extensions = to_lookup(config.header_extensions)
  local ignored_dirs = to_lookup(config.ignored_dirs)
  local source_excluded_dirs = to_lookup(config.source_excluded_dirs)

  local sources = {}
  local source_seen = {}
  local include_dirs = { [root] = true }

  local function add_source(path)
    path = vim.fs.normalize(path)
    if not source_seen[path] then
      source_seen[path] = true
      table.insert(sources, path)
    end
  end

  local function walk(directory, relative_directory, sources_allowed)
    local scanner = uv.fs_scandir(directory)
    if not scanner then
      return
    end

    while true do
      local name, entry_type = uv.fs_scandir_next(scanner)
      if not name then
        break
      end

      local absolute_path = vim.fs.joinpath(directory, name)
      local relative_path = relative_directory == ""
          and name
        or (relative_directory .. "/" .. name)

      if entry_type == "directory" then
        local lower_name = name:lower()
        local generated_build_dir = lower_name:match("^cmake%-build")
          or lower_name:match("^build%-")

        if not ignored_dirs[lower_name] and not generated_build_dir then
          walk(
            absolute_path,
            relative_path,
            sources_allowed and not source_excluded_dirs[lower_name]
          )
        end
      elseif entry_type == "file" then
        local extension = name:match("%.([^%.]+)$")
        extension = extension and extension:lower() or ""

        if header_extensions[extension] then
          include_dirs[vim.fs.normalize(directory)] = true
        elseif sources_allowed
          and source_extensions[extension]
          and not matches_any_pattern(relative_path, config.excluded_source_patterns)
        then
          add_source(absolute_path)
        end
      end
    end
  end

  walk(root, "", true)

  for _, source in ipairs(config.extra_sources) do
    add_source(resolve_path(root, source))
  end

  for _, directory in ipairs(config.extra_include_dirs) do
    include_dirs[resolve_path(root, directory)] = true
  end

  table.sort(sources)

  local sorted_include_dirs = {}
  for directory in pairs(include_dirs) do
    table.insert(sorted_include_dirs, directory)
  end
  table.sort(sorted_include_dirs)

  return sources, sorted_include_dirs
end

-- GCC response files remove normal shell command-length limits.
local function response_file_quote(argument)
  argument = tostring(argument)
  argument = argument:gsub("\\", "\\\\"):gsub('"', '\\"')
  return '"' .. argument .. '"'
end

local function posix_quote(argument)
  argument = tostring(argument)
  return "'" .. argument:gsub("'", "'\\''") .. "'"
end

local function windows_batch_quote(argument)
  argument = tostring(argument):gsub("%%", "%%%%")
  return '"' .. argument:gsub('"', '\\"') .. '"'
end

local function project_build_paths(root)
  local root_hash = vim.fn.sha256(root):sub(1, 16)
  local project_name = vim.fs.basename(root):gsub("[^%w_.-]", "_")
  if project_name == "" then
    project_name = "project"
  end

  local build_dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "runp", root_hash)
  local extension = vim.fn.has("win32") == 1 and ".exe" or ""

  return {
    directory = build_dir,
    binary = vim.fs.joinpath(build_dir, project_name .. extension),
    response = vim.fs.joinpath(build_dir, "compiler-arguments.rsp"),
    script = vim.fs.joinpath(
      build_dir,
      vim.fn.has("win32") == 1 and "build-and-run.cmd" or "build-and-run.sh"
    ),
  }
end

local function write_response_file(paths, sources, include_dirs)
  local arguments = { "-std=" .. config.cpp_standard }

  vim.list_extend(arguments, config.compiler_flags)

  for _, directory in ipairs(include_dirs) do
    table.insert(arguments, "-I")
    table.insert(arguments, directory)
  end

  vim.list_extend(arguments, sources)
  vim.list_extend(arguments, config.linker_flags)
  table.insert(arguments, "-o")
  table.insert(arguments, paths.binary)

  local lines = {}
  for _, argument in ipairs(arguments) do
    table.insert(lines, response_file_quote(argument))
  end

  return vim.fn.writefile(lines, paths.response) == 0
end

local function write_posix_script(paths, source_count)
  local run_command = { posix_quote(paths.binary) }
  for _, argument in ipairs(config.program_args) do
    table.insert(run_command, posix_quote(argument))
  end

  local lines = {
    "#!/bin/sh",
    "printf '%s\\n' " .. posix_quote(
      string.format("RunP: compiling %d C++ source file%s...", source_count, source_count == 1 and "" or "s")
    ),
    posix_quote(config.compiler) .. " " .. posix_quote("@" .. paths.response),
    "runp_compile_status=$?",
    "if [ \"$runp_compile_status\" -ne 0 ]; then",
    "  printf '\\nRunP: compilation failed with exit code %s.\\n' \"$runp_compile_status\"",
    "  exit \"$runp_compile_status\"",
    "fi",
    "printf '\\n%s\\n' " .. posix_quote("RunP: compilation succeeded. Running program..."),
    table.concat(run_command, " "),
    "runp_program_status=$?",
    "printf '\\nRunP: program exited with code %s.\\n' \"$runp_program_status\"",
    "exit \"$runp_program_status\"",
  }

  return vim.fn.writefile(lines, paths.script) == 0
end

local function write_windows_script(paths, source_count)
  local run_command = { windows_batch_quote(paths.binary) }
  for _, argument in ipairs(config.program_args) do
    table.insert(run_command, windows_batch_quote(argument))
  end

  local source_word = source_count == 1 and "file" or "files"
  local lines = {
    "@echo off",
    string.format("echo RunP: compiling %d C++ source %s...", source_count, source_word),
    windows_batch_quote(config.compiler) .. " " .. windows_batch_quote("@" .. paths.response),
    "if errorlevel 1 (",
    "  echo.",
    "  echo RunP: compilation failed.",
    "  exit /b 1",
    ")",
    "echo.",
    "echo RunP: compilation succeeded. Running program...",
    table.concat(run_command, " "),
    "set runp_program_status=%errorlevel%",
    "echo.",
    "echo RunP: program exited with code %runp_program_status%.",
    "exit /b %runp_program_status%",
  }

  return vim.fn.writefile(lines, paths.script) == 0
end

local function prepare_build(root, sources, include_dirs)
  local paths = project_build_paths(root)
  if vim.fn.mkdir(paths.directory, "p") == 0 and vim.fn.isdirectory(paths.directory) ~= 1 then
    return nil, "Could not create the RunP build directory."
  end

  if not write_response_file(paths, sources, include_dirs) then
    return nil, "Could not write the compiler response file."
  end

  local script_written
  if vim.fn.has("win32") == 1 then
    script_written = write_windows_script(paths, #sources)
  else
    script_written = write_posix_script(paths, #sources)
  end

  if not script_written then
    return nil, "Could not write the build script."
  end

  return paths
end

local function canonical_path(path)
  local canonical = uv.fs_realpath(path) or vim.fs.normalize(path)
  canonical = canonical:gsub("[\\/]+$", "")

  if vim.fn.has("win32") == 1 then
    canonical = canonical:lower()
  end

  return canonical
end

local function paths_are_equal(left, right)
  return canonical_path(left) == canonical_path(right)
end

local function read_file_lines(path)
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok then
    return nil
  end
  return lines
end

local function cmake_cache_value(lines, key)
  for _, line in ipairs(lines) do
    local cached_key, value = line:match("^([^:]+):[^=]*=(.*)$")
    if cached_key == key then
      return value
    end
  end
  return nil
end

local function directory_has_entry(build_dir, suffix, entry_type)
  local scanner = uv.fs_scandir(build_dir)
  if not scanner then
    return false
  end

  while true do
    local name, found_type = uv.fs_scandir_next(scanner)
    if not name then
      return false
    end

    if found_type == entry_type and name:sub(-#suffix):lower() == suffix:lower() then
      return true
    end
  end
end

local function cmake_build_files_exist(build_dir, generator)
  if vim.fn.isdirectory(vim.fs.joinpath(build_dir, "CMakeFiles")) ~= 1 then
    return false
  end

  generator = generator or ""
  if generator:find("Ninja", 1, true) then
    return vim.fn.filereadable(vim.fs.joinpath(build_dir, "build.ninja")) == 1
  end
  if generator:find("Makefiles", 1, true) then
    return vim.fn.filereadable(vim.fs.joinpath(build_dir, "Makefile")) == 1
  end
  if generator:find("Visual Studio", 1, true) then
    return directory_has_entry(build_dir, ".sln", "file")
  end
  if generator == "Xcode" then
    return directory_has_entry(build_dir, ".xcodeproj", "directory")
  end

  return uv.fs_stat(vim.fs.joinpath(build_dir, "CMakeFiles", "cmake.check_cache")) ~= nil
end

local function inspect_cmake_build_tree(root, build_dir)
  local cache_path = vim.fs.joinpath(build_dir, "CMakeCache.txt")
  if vim.fn.filereadable(cache_path) ~= 1 then
    return false
  end

  local cache_lines = read_file_lines(cache_path)
  if not cache_lines then
    return false
  end

  local cached_root = cmake_cache_value(cache_lines, "CMAKE_HOME_DIRECTORY")
  if not cached_root then
    return false
  end
  if not paths_are_equal(cached_root, root) then
    return nil, string.format(
      "The CMake build directory belongs to %s, not %s. Remove it or choose another cmake_build_dir.",
      cached_root,
      root
    )
  end

  local cached_build_dir = cmake_cache_value(cache_lines, "CMAKE_CACHEFILE_DIR")
  if cached_build_dir and not paths_are_equal(cached_build_dir, build_dir) then
    return nil, string.format(
      "The CMake cache was created in %s, not %s. Remove it or choose another cmake_build_dir.",
      cached_build_dir,
      build_dir
    )
  end

  local generator = cmake_cache_value(cache_lines, "CMAKE_GENERATOR")
  return cmake_build_files_exist(build_dir, generator)
end

local function cmake_build_paths(root)
  local build_dir = resolve_path(root, config.cmake_build_dir)
  local root_hash = vim.fn.sha256(root .. "|" .. build_dir):sub(1, 16)
  local helper_dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "runp", root_hash)
  local api_root = vim.fs.joinpath(build_dir, ".cmake", "api", "v1")

  return {
    build_dir = build_dir,
    build_argument = path_is_absolute(config.cmake_build_dir)
        and build_dir
      or config.cmake_build_dir,
    helper_dir = helper_dir,
    query = vim.fs.joinpath(api_root, "query", "client-runp", "codemodel-v2"),
    reply_dir = vim.fs.joinpath(api_root, "reply"),
    resolver = vim.fs.joinpath(helper_dir, "resolve-cmake-executable.cmake"),
    executable_record = vim.fs.joinpath(helper_dir, "cmake-executable.txt"),
    target_record = vim.fs.joinpath(helper_dir, "cmake-target.txt"),
    script = vim.fs.joinpath(
      helper_dir,
      vim.fn.has("win32") == 1 and "cmake-build-and-run.cmd" or "cmake-build-and-run.sh"
    ),
  }
end

local function read_json_file(path)
  local lines = read_file_lines(path)
  if not lines then
    return nil
  end

  local ok, decoded = pcall(vim.json.decode, table.concat(lines, "\n"))
  if not ok then
    return nil
  end
  return decoded
end

local function cmake_file_api_ready(paths)
  local scanner = uv.fs_scandir(paths.reply_dir)
  if not scanner then
    return false
  end

  local indexes = {}
  while true do
    local name, entry_type = uv.fs_scandir_next(scanner)
    if not name then
      break
    end
    if entry_type == "file" and name:match("^index%-.+%.json$") then
      table.insert(indexes, name)
    end
  end
  table.sort(indexes, function(left, right)
    return left > right
  end)

  for _, name in ipairs(indexes) do
    local index = read_json_file(vim.fs.joinpath(paths.reply_dir, name))
    local client = index and index.reply and index.reply["client-runp"]
    local response = client and client["codemodel-v2"]
    if type(response) == "table" and type(response.jsonFile) == "string" then
      local codemodel_path = vim.fs.joinpath(paths.reply_dir, response.jsonFile)
      local codemodel = read_json_file(codemodel_path)
      if type(codemodel) == "table" and type(codemodel.configurations) == "table" then
        local complete = #codemodel.configurations > 0
        for _, configuration in ipairs(codemodel.configurations) do
          for _, target in ipairs(configuration.targets or {}) do
            if type(target.jsonFile) ~= "string"
              or vim.fn.filereadable(vim.fs.joinpath(paths.reply_dir, target.jsonFile)) ~= 1
            then
              complete = false
              break
            end
          end
          if not complete then
            break
          end
        end
        if complete then
          return true
        end
      end
    end
  end

  return false
end

-- CMakeLists.txt is a programming language, so CMake's evaluated File API
-- codemodel is the reliable source of executable targets and artifact paths.
local cmake_resolver_script = [[
cmake_minimum_required(VERSION 3.19)

foreach(runp_required
    RUNP_BUILD_DIR
    RUNP_SOURCE_ROOT
    RUNP_OUTPUT_EXECUTABLE
    RUNP_OUTPUT_TARGET)
  if(NOT DEFINED ${runp_required} OR "${${runp_required}}" STREQUAL "")
    message(FATAL_ERROR "RunP did not provide ${runp_required}.")
  endif()
endforeach()

file(GLOB runp_indexes LIST_DIRECTORIES false
  "${RUNP_BUILD_DIR}/.cmake/api/v1/reply/index-*.json")
if(NOT runp_indexes)
  message(FATAL_ERROR "CMake File API did not produce an index reply.")
endif()
list(SORT runp_indexes COMPARE NATURAL ORDER DESCENDING)

set(runp_codemodel_file "")
foreach(runp_index IN LISTS runp_indexes)
  file(READ "${runp_index}" runp_index_json)
  string(JSON runp_candidate ERROR_VARIABLE runp_json_error
    GET "${runp_index_json}" reply client-runp codemodel-v2 jsonFile)
  if(runp_json_error STREQUAL "NOTFOUND")
    set(runp_codemodel_file "${runp_candidate}")
    break()
  endif()
endforeach()

if(runp_codemodel_file STREQUAL "")
  message(FATAL_ERROR "CMake File API did not return the RunP codemodel query.")
endif()

set(runp_reply_dir "${RUNP_BUILD_DIR}/.cmake/api/v1/reply")
file(READ "${runp_reply_dir}/${runp_codemodel_file}" runp_codemodel_json)
string(JSON runp_configuration_count ERROR_VARIABLE runp_json_error
  LENGTH "${runp_codemodel_json}" configurations)
if(NOT runp_json_error STREQUAL "NOTFOUND" OR runp_configuration_count EQUAL 0)
  message(FATAL_ERROR "The CMake codemodel has no build configurations.")
endif()

set(runp_configuration_index 0)
load_cache("${RUNP_BUILD_DIR}" READ_WITH_PREFIX runp_cache_
  CMAKE_BUILD_TYPE CMAKE_DEFAULT_BUILD_TYPE)
set(runp_native_configuration "")
if(DEFINED runp_cache_CMAKE_BUILD_TYPE
    AND NOT runp_cache_CMAKE_BUILD_TYPE STREQUAL "")
  set(runp_native_configuration "${runp_cache_CMAKE_BUILD_TYPE}")
elseif(DEFINED runp_cache_CMAKE_DEFAULT_BUILD_TYPE
    AND NOT runp_cache_CMAKE_DEFAULT_BUILD_TYPE STREQUAL "")
  set(runp_native_configuration "${runp_cache_CMAKE_DEFAULT_BUILD_TYPE}")
endif()
if(NOT runp_native_configuration STREQUAL "")
  math(EXPR runp_configuration_last "${runp_configuration_count} - 1")
  foreach(runp_i RANGE 0 ${runp_configuration_last})
    string(JSON runp_configuration_name
      GET "${runp_codemodel_json}" configurations ${runp_i} name)
    if(runp_configuration_name STREQUAL runp_native_configuration)
      set(runp_configuration_index ${runp_i})
      break()
    endif()
  endforeach()
endif()

string(JSON runp_target_count LENGTH "${runp_codemodel_json}"
  configurations ${runp_configuration_index} targets)

set(runp_requested_source "${RUNP_SOURCE}")
if(NOT runp_requested_source STREQUAL "")
  get_filename_component(runp_requested_source
    "${runp_requested_source}" ABSOLUTE BASE_DIR "${RUNP_SOURCE_ROOT}")
  if(WIN32)
    string(TOLOWER "${runp_requested_source}" runp_requested_source)
  endif()
endif()

set(runp_executable_count 0)
set(runp_executable_names "")
set(runp_source_match_indexes "")
if(runp_target_count GREATER 0)
  math(EXPR runp_target_last "${runp_target_count} - 1")
  foreach(runp_i RANGE 0 ${runp_target_last})
    string(JSON runp_target_file GET "${runp_codemodel_json}"
      configurations ${runp_configuration_index} targets ${runp_i} jsonFile)
    file(READ "${runp_reply_dir}/${runp_target_file}" runp_target_json)
    string(JSON runp_target_type GET "${runp_target_json}" type)
    if(NOT runp_target_type STREQUAL "EXECUTABLE")
      continue()
    endif()

    string(JSON runp_artifact_count ERROR_VARIABLE runp_json_error
      LENGTH "${runp_target_json}" artifacts)
    if(NOT runp_json_error STREQUAL "NOTFOUND" OR runp_artifact_count EQUAL 0)
      continue()
    endif()

    string(JSON runp_target_name GET "${runp_target_json}" name)
    string(JSON runp_artifact GET "${runp_target_json}" artifacts 0 path)
    get_filename_component(runp_artifact
      "${runp_artifact}" ABSOLUTE BASE_DIR "${RUNP_BUILD_DIR}")

    math(EXPR runp_executable_count "${runp_executable_count} + 1")
    set("runp_executable_${runp_executable_count}_name" "${runp_target_name}")
    set("runp_executable_${runp_executable_count}_artifact" "${runp_artifact}")
    list(APPEND runp_executable_names "${runp_target_name}")

    set(runp_source_matches FALSE)
    if(NOT runp_requested_source STREQUAL "")
      string(JSON runp_source_count ERROR_VARIABLE runp_json_error
        LENGTH "${runp_target_json}" sources)
      if(runp_json_error STREQUAL "NOTFOUND" AND runp_source_count GREATER 0)
        math(EXPR runp_source_last "${runp_source_count} - 1")
        foreach(runp_source_i RANGE 0 ${runp_source_last})
          string(JSON runp_target_source GET "${runp_target_json}"
            sources ${runp_source_i} path)
          get_filename_component(runp_target_source
            "${runp_target_source}" ABSOLUTE BASE_DIR "${RUNP_SOURCE_ROOT}")
          if(WIN32)
            string(TOLOWER "${runp_target_source}" runp_target_source)
          endif()
          if(runp_target_source STREQUAL runp_requested_source)
            set(runp_source_matches TRUE)
            break()
          endif()
        endforeach()
      endif()
    endif()

    if(runp_source_matches)
      list(APPEND runp_source_match_indexes ${runp_executable_count})
    endif()
  endforeach()
endif()

if(runp_executable_count EQUAL 0)
  message(FATAL_ERROR "The CMake project does not define a runnable executable target.")
endif()

set(runp_selected_index 0)
if(DEFINED RUNP_TARGET AND NOT RUNP_TARGET STREQUAL "")
  foreach(runp_i RANGE 1 ${runp_executable_count})
    set(runp_name_variable "runp_executable_${runp_i}_name")
    if("${${runp_name_variable}}" STREQUAL RUNP_TARGET)
      set(runp_selected_index ${runp_i})
      break()
    endif()
  endforeach()
  if(runp_selected_index EQUAL 0)
    list(JOIN runp_executable_names ", " runp_available_targets)
    message(FATAL_ERROR
      "CMake executable target '${RUNP_TARGET}' was not found. Available targets: ${runp_available_targets}")
  endif()
else()
  list(LENGTH runp_source_match_indexes runp_source_match_count)
  if(runp_source_match_count EQUAL 1)
    list(GET runp_source_match_indexes 0 runp_selected_index)
  elseif(runp_executable_count EQUAL 1)
    set(runp_selected_index 1)
  else()
    list(JOIN runp_executable_names ", " runp_available_targets)
    message(FATAL_ERROR
      "This project has multiple executable targets (${runp_available_targets}). Open a source file unique to one target or set vim.g.runp_config.cmake_target.")
  endif()
endif()

set(runp_name_variable "runp_executable_${runp_selected_index}_name")
set(runp_artifact_variable "runp_executable_${runp_selected_index}_artifact")
file(WRITE "${RUNP_OUTPUT_TARGET}" "${${runp_name_variable}}\n")
file(WRITE "${RUNP_OUTPUT_EXECUTABLE}" "${${runp_artifact_variable}}\n")
]]

local function write_cmake_resolver(paths)
  local lines = vim.split(cmake_resolver_script, "\n", { plain = true })
  return vim.fn.writefile(lines, paths.resolver) == 0
end

local function quoted_command(arguments, quote)
  local quoted = {}
  for _, argument in ipairs(arguments) do
    table.insert(quoted, quote(argument))
  end
  return table.concat(quoted, " ")
end

local function cmake_configure_command(paths)
  local arguments = { config.cmake, "-B", paths.build_argument }
  vim.list_extend(arguments, config.cmake_configure_args)
  return arguments
end

local function cmake_build_command(paths)
  local arguments = { config.cmake, "--build", paths.build_argument }
  vim.list_extend(arguments, config.cmake_build_args)
  return arguments
end

local function cmake_resolver_command(paths, root, current_source)
  return {
    config.cmake,
    "-DRUNP_BUILD_DIR=" .. paths.build_dir,
    "-DRUNP_SOURCE_ROOT=" .. root,
    "-DRUNP_SOURCE=" .. (current_source or ""),
    "-DRUNP_TARGET=" .. (config.cmake_target or ""),
    "-DRUNP_OUTPUT_EXECUTABLE=" .. paths.executable_record,
    "-DRUNP_OUTPUT_TARGET=" .. paths.target_record,
    "-P",
    paths.resolver,
  }
end

local function write_cmake_posix_script(paths, root, current_source, needs_configure, reason)
  local lines = { "#!/bin/sh" }

  if needs_configure then
    table.insert(lines, "printf '%s\\n' " .. posix_quote("CMake RunP: " .. reason))
    table.insert(lines, quoted_command(cmake_configure_command(paths), posix_quote))
    vim.list_extend(lines, {
      "runp_configure_status=$?",
      "if [ \"$runp_configure_status\" -ne 0 ]; then",
      "  printf '\\nCMake RunP: configuration failed with exit code %s.\\n' \"$runp_configure_status\"",
      "  exit \"$runp_configure_status\"",
      "fi",
    })
  else
    table.insert(lines, "printf '%s\\n' " .. posix_quote(
      "CMake RunP: existing build files found; skipping configuration."
    ))
  end

  vim.list_extend(lines, {
    "printf '\\n%s\\n' " .. posix_quote("CMake RunP: building project..."),
    quoted_command(cmake_build_command(paths), posix_quote),
    "runp_build_status=$?",
    "if [ \"$runp_build_status\" -ne 0 ]; then",
    "  printf '\\nCMake RunP: build failed with exit code %s.\\n' \"$runp_build_status\"",
    "  exit \"$runp_build_status\"",
    "fi",
    quoted_command(cmake_resolver_command(paths, root, current_source), posix_quote),
    "runp_resolver_status=$?",
    "if [ \"$runp_resolver_status\" -ne 0 ]; then",
    "  printf '\\n%s\\n' " .. posix_quote("CMake RunP: could not resolve an executable target."),
    "  exit \"$runp_resolver_status\"",
    "fi",
    "runp_executable=",
    "runp_target=",
    "IFS= read -r runp_executable < " .. posix_quote(paths.executable_record),
    "IFS= read -r runp_target < " .. posix_quote(paths.target_record),
    "if [ -z \"$runp_executable\" ] || [ ! -f \"$runp_executable\" ]; then",
    "  printf '\\n%s\\n' " .. posix_quote(
      "CMake RunP: the selected executable artifact was not produced by the build."
    ),
    "  exit 1",
    "fi",
    "printf '\\nCMake RunP: build succeeded. Running target %s...\\n' \"$runp_target\"",
  })

  local run_command = { '"$runp_executable"' }
  for _, argument in ipairs(config.program_args) do
    table.insert(run_command, posix_quote(argument))
  end
  table.insert(lines, table.concat(run_command, " "))
  vim.list_extend(lines, {
    "runp_program_status=$?",
    "printf '\\nCMake RunP: program exited with code %s.\\n' \"$runp_program_status\"",
    "exit \"$runp_program_status\"",
  })

  return vim.fn.writefile(lines, paths.script) == 0
end

local function write_cmake_windows_script(paths, root, current_source, needs_configure, reason)
  local lines = { "@echo off" }

  if needs_configure then
    vim.list_extend(lines, {
      "echo CMake RunP: " .. reason,
      quoted_command(cmake_configure_command(paths), windows_batch_quote),
      "if errorlevel 1 (",
      "  echo.",
      "  echo CMake RunP: configuration failed.",
      "  exit /b 1",
      ")",
    })
  else
    table.insert(lines, "echo CMake RunP: existing build files found; skipping configuration.")
  end

  vim.list_extend(lines, {
    "echo.",
    "echo CMake RunP: building project...",
    quoted_command(cmake_build_command(paths), windows_batch_quote),
    "if errorlevel 1 (",
    "  echo.",
    "  echo CMake RunP: build failed.",
    "  exit /b 1",
    ")",
    quoted_command(cmake_resolver_command(paths, root, current_source), windows_batch_quote),
    "if errorlevel 1 (",
    "  echo.",
    "  echo CMake RunP: could not resolve an executable target.",
    "  exit /b 1",
    ")",
    "set \"runp_executable=\"",
    "set \"runp_target=\"",
    "set /p \"runp_executable=\"<" .. windows_batch_quote(paths.executable_record),
    "set /p \"runp_target=\"<" .. windows_batch_quote(paths.target_record),
    "if not defined runp_executable (",
    "  echo.",
    "  echo CMake RunP: CMake did not report an executable artifact.",
    "  exit /b 1",
    ")",
    "if not exist \"%runp_executable%\" (",
    "  echo.",
    "  echo CMake RunP: the selected executable artifact was not produced by the build.",
    "  exit /b 1",
    ")",
    "echo.",
    "echo CMake RunP: build succeeded. Running target %runp_target%...",
  })

  local run_command = { '"%runp_executable%"' }
  for _, argument in ipairs(config.program_args) do
    table.insert(run_command, windows_batch_quote(argument))
  end
  table.insert(lines, table.concat(run_command, " "))
  vim.list_extend(lines, {
    "set runp_program_status=%errorlevel%",
    "echo.",
    "echo CMake RunP: program exited with code %runp_program_status%.",
    "exit /b %runp_program_status%",
  })

  return vim.fn.writefile(lines, paths.script) == 0
end

local function prepare_cmake_build(root, current_source)
  local paths = cmake_build_paths(root)
  local configured, error_message = inspect_cmake_build_tree(root, paths.build_dir)
  if configured == nil then
    return nil, error_message
  end

  if vim.fn.mkdir(paths.helper_dir, "p") == 0 and vim.fn.isdirectory(paths.helper_dir) ~= 1 then
    return nil, "Could not create the CMake RunP helper directory."
  end

  local query_dir = vim.fs.dirname(paths.query)
  if vim.fn.mkdir(query_dir, "p") == 0 and vim.fn.isdirectory(query_dir) ~= 1 then
    return nil, "Could not create the CMake File API query directory."
  end
  if vim.fn.writefile({}, paths.query) ~= 0 then
    return nil, "Could not write the CMake File API query."
  end

  local api_ready = cmake_file_api_ready(paths)
  local needs_configure = not configured or not api_ready
  local reason = configured
      and "refreshing target metadata..."
    or "configuring project..."

  if not write_cmake_resolver(paths) then
    return nil, "Could not write the CMake target resolver."
  end

  local script_written
  if vim.fn.has("win32") == 1 then
    script_written = write_cmake_windows_script(
      paths,
      root,
      current_source,
      needs_configure,
      reason
    )
  else
    script_written = write_cmake_posix_script(
      paths,
      root,
      current_source,
      needs_configure,
      reason
    )
  end

  if not script_written then
    return nil, "Could not write the CMake build script."
  end

  return paths
end

local function stop_active_job(show_message)
  if not state.job_id then
    return false
  end

  local job_id = state.job_id
  state.job_id = nil
  pcall(vim.fn.jobstop, job_id)

  if show_message then
    notify("Stopped the active program.")
  end

  return true
end

local function find_code_window()
  if window_is_in_current_tab(state.source_win) then
    return state.source_win
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if win ~= state.terminal_win then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype ~= "terminal" then
        return win
      end
    end
  end

  return nil
end

function M.focus_code()
  local code_win = find_code_window()
  if code_win then
    state.source_win = code_win
    vim.api.nvim_set_current_win(code_win)
  end
end

function M.focus_terminal()
  if not window_is_in_current_tab(state.terminal_win) then
    notify("Run the project first with :R, :RunP, :T, or :CMakeRunP.", vim.log.levels.WARN)
    return
  end

  vim.api.nvim_set_current_win(state.terminal_win)
  if state.job_id and config.start_in_terminal then
    vim.cmd("startinsert")
  end
end

function M.toggle_focus()
  if vim.api.nvim_get_current_win() == state.terminal_win then
    M.focus_code()
  else
    M.focus_terminal()
  end
end

local function set_terminal_keymaps(buf)
  local options = { buffer = buf, silent = true }
  local leave_terminal = [[<C-\><C-n>]]
  local focus_left = leave_terminal .. [[<C-w>h]]

  vim.keymap.set("t", config.keys.focus_code, focus_left, vim.tbl_extend("force", options, {
    desc = "RunP: focus code",
  }))
  vim.keymap.set("t", config.keys.toggle, focus_left, vim.tbl_extend("force", options, {
    desc = "RunP: toggle output and code",
  }))
  vim.keymap.set("t", config.keys.terminal_normal, leave_terminal, vim.tbl_extend("force", options, {
    desc = "RunP: enter terminal-normal mode",
  }))
  vim.keymap.set("n", config.keys.focus_code, M.focus_code, vim.tbl_extend("force", options, {
    desc = "RunP: focus code",
  }))
  vim.keymap.set("n", config.keys.toggle, M.focus_code, vim.tbl_extend("force", options, {
    desc = "RunP: toggle output and code",
  }))
end

local function create_terminal_window()
  if window_is_in_current_tab(state.terminal_win) then
    return state.terminal_win
  end

  local current_win = vim.api.nvim_get_current_win()
  if current_win ~= state.terminal_win then
    state.source_win = current_win
  end

  vim.cmd("botright vsplit")
  vim.cmd("wincmd L")

  local terminal_win = vim.api.nvim_get_current_win()
  local available_width = math.max(vim.o.columns - 24, 20)
  local requested_width = math.max(
    config.minimum_terminal_width,
    math.floor(vim.o.columns * config.terminal_width)
  )

  pcall(vim.api.nvim_win_set_width, terminal_win, math.min(requested_width, available_width))
  state.terminal_win = terminal_win
  return terminal_win
end

local function terminal_job_command(script_path)
  if vim.fn.has("win32") == 1 then
    return { vim.env.COMSPEC or "cmd.exe", "/d", "/s", "/c", script_path }
  end
  return { "sh", script_path }
end

local function launch_terminal(paths, root)
  stop_active_job(false)

  local old_terminal_buf = state.terminal_buf
  local terminal_win = create_terminal_window()
  local terminal_buf = vim.api.nvim_create_buf(false, true)

  vim.api.nvim_set_current_win(terminal_win)
  vim.api.nvim_win_set_buf(terminal_win, terminal_buf)
  state.terminal_buf = terminal_buf

  vim.bo[terminal_buf].buflisted = false
  vim.bo[terminal_buf].bufhidden = "wipe"
  vim.bo[terminal_buf].swapfile = false
  vim.bo[terminal_buf].filetype = "runp_terminal"
  vim.wo[terminal_win].number = false
  vim.wo[terminal_win].relativenumber = false
  vim.wo[terminal_win].signcolumn = "no"

  set_terminal_keymaps(terminal_buf)

  local job_id
  job_id = vim.fn.jobstart(terminal_job_command(paths.script), {
    cwd = root,
    term = true,
    on_exit = function(_, _)
      vim.schedule(function()
        if state.job_id == job_id then
          state.job_id = nil
        end
      end)
    end,
  })

  if job_id <= 0 then
    notify("Could not start the RunP terminal job.", vim.log.levels.ERROR)
    return false
  end

  state.job_id = job_id

  if is_valid_buffer(old_terminal_buf) and old_terminal_buf ~= terminal_buf then
    pcall(vim.api.nvim_buf_delete, old_terminal_buf, { force = true })
  end

  if config.start_in_terminal then
    vim.cmd("startinsert")
  else
    M.focus_code()
  end

  return true
end

function M.run()
  if vim.fn.executable(config.compiler) ~= 1 then
    notify(config.compiler .. " was not found in PATH.", vim.log.levels.ERROR)
    return
  end

  local current_win = vim.api.nvim_get_current_win()
  if current_win ~= state.terminal_win then
    state.source_win = current_win
  end

  local root = detect_project_root()
  state.root = root

  if not save_project_buffers(root) then
    return
  end

  local sources, include_dirs = scan_project(root)
  if #sources == 0 then
    notify("No C++ source files were found under " .. root .. ".", vim.log.levels.ERROR)
    return
  end

  local paths, error_message = prepare_build(root, sources, include_dirs)
  if not paths then
    notify(error_message, vim.log.levels.ERROR)
    return
  end

  launch_terminal(paths, root)
end

function M.cmake_run()
  if vim.fn.executable(config.cmake) ~= 1 then
    notify(config.cmake .. " was not found in PATH.", vim.log.levels.ERROR)
    return
  end

  if type(config.cmake_build_dir) ~= "string" or config.cmake_build_dir == "" then
    notify("cmake_build_dir must be a non-empty path.", vim.log.levels.ERROR)
    return
  end

  local current_win = vim.api.nvim_get_current_win()
  if current_win ~= state.terminal_win then
    state.source_win = current_win
  end

  local root = detect_cmake_project_root()
  if not root then
    notify("No CMakeLists.txt was found in this file's parent directories.", vim.log.levels.ERROR)
    return
  end
  state.root = root

  if not save_project_buffers(root) then
    return
  end

  local source_buf = vim.api.nvim_get_current_buf()
  if source_buf == state.terminal_buf and is_valid_window(state.source_win) then
    source_buf = vim.api.nvim_win_get_buf(state.source_win)
  end
  local current_source = vim.api.nvim_buf_get_name(source_buf)
  if current_source == "" or not path_is_inside(current_source, root) then
    current_source = nil
  else
    local source_stat = uv.fs_stat(current_source)
    if not source_stat or source_stat.type ~= "file" then
      current_source = nil
    else
      current_source = vim.fs.normalize(current_source)
    end
  end

  local paths, error_message = prepare_cmake_build(root, current_source)
  if not paths then
    notify(error_message, vim.log.levels.ERROR)
    return
  end

  launch_terminal(paths, root)
end

function M.stop()
  if not stop_active_job(true) then
    notify("No program is currently running.", vim.log.levels.WARN)
  end
end

function M.close()
  stop_active_job(false)

  local code_win = find_code_window()
  if is_valid_window(state.terminal_win) then
    pcall(vim.api.nvim_win_close, state.terminal_win, true)
  end
  if is_valid_buffer(state.terminal_buf) then
    pcall(vim.api.nvim_buf_delete, state.terminal_buf, { force = true })
  end

  state.terminal_win = nil
  state.terminal_buf = nil

  if is_valid_window(code_win) then
    state.source_win = code_win
    vim.api.nvim_set_current_win(code_win)
  end
end

function M.setup(options)
  config = merge_config(options)

  vim.api.nvim_create_user_command("R", M.run, {
    desc = "Compile and run the current C++ project",
    force = true,
  })
  vim.api.nvim_create_user_command("RunP", M.run, {
    desc = "Compile and run the current C++ project",
    force = true,
  })
  vim.api.nvim_create_user_command("T", M.cmake_run, {
    desc = "Configure, build, and run the current CMake project",
    force = true,
  })
  vim.api.nvim_create_user_command("CMakeRunP", M.cmake_run, {
    desc = "Configure, build, and run the current CMake project",
    force = true,
  })
  vim.api.nvim_create_user_command("RunPStop", M.stop, {
    desc = "Stop the active RunP program",
    force = true,
  })
  vim.api.nvim_create_user_command("RunPClose", M.close, {
    desc = "Close the RunP output terminal",
    force = true,
  })

  vim.keymap.set("n", config.keys.focus_terminal, M.focus_terminal, {
    silent = true,
    desc = "RunP: focus output terminal",
  })
  vim.keymap.set("n", config.keys.toggle, M.toggle_focus, {
    silent = true,
    desc = "RunP: toggle output and code",
  })
end

return M
