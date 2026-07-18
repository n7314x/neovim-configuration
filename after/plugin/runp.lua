-- RunP: a single-file C++ project runner for Neovim 0.11+
--
-- Recommended location:
--   ~/.config/nvim/plugin/runp.lua
--
-- Neovim automatically loads Lua files from the plugin directory.

local M = {}
local uv = vim.uv

local defaults = {
  compiler = "g++",
  cpp_standard = "c++20",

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
    notify("Run the project first with :R or :RunP.", vim.log.levels.WARN)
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

-- Edit the defaults near the top of this file for permanent customization.
-- You may also define vim.g.runp_config before this file loads.
M.setup(vim.g.runp_config or {})

return M
