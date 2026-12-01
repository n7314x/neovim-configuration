-- coding_timer.lua
--
-- A self-contained Neovim coding tracker.
-- Loaded by plugin/coding_timer.lua.
--
-- It records active coding time, projects, edited files, saved line changes,
-- languages, and daily/weekly totals in a JSON text file under Neovim's data
-- directory. Bounded snapshots protect memory while calculating line changes.

if vim.g.loaded_coding_timer == 1 then
  return
end
vim.g.loaded_coding_timer = 1

local uv = vim.uv or vim.loop
local api = vim.api

local VERSION = 2
local GROUP_NAME = "CodingTimer"
local NS_PER_SECOND = 1e9

-- Change these values if you want different behavior.
local config = {
  -- Stop counting after this many seconds without keyboard/cursor activity.
  idle_timeout_seconds = 120,

  -- How often the active timer is checked.
  update_interval_seconds = 5,

  -- How often unsaved statistics are written to disk.
  save_interval_seconds = 30,

  -- JSON is a normal text format. On Linux, this normally becomes:
  -- ~/.local/share/nvim/coding-timer/stats.json
  data_file = vim.fn.stdpath("data") .. "/coding-timer/stats.json",

  install_date = "July 17, 2026",

  -- A file must remain current for this long before its time starts counting.
  minimum_file_seconds = 2,

  -- Project markers are checked in priority order. Markers grouped together
  -- have equal priority, which Neovim 0.12 supports through vim.fs.root().
  project_markers = {
    { ".git", ".hg" },
    { "CMakeLists.txt", "meson.build", "Makefile" },
    { "package.json", "deno.json", "deno.jsonc" },
    { "Cargo.toml", "go.mod", "pyproject.toml", "setup.py" },
    { "pom.xml", "build.gradle", "build.gradle.kts" },
  },

  -- Snapshot limits protect memory while preserving time tracking. Files over
  -- either per-file limit still track time, language, project, and saves, but
  -- line additions/removals are skipped for that file.
  max_snapshot_files = 30,
  max_snapshot_bytes = 1024 * 1024,
  max_snapshot_lines = 30000,

  -- These session-wide budgets stop several medium files from collectively
  -- consuming too much memory. The line budget also bounds Lua table overhead.
  max_snapshot_total_bytes = 8 * 1024 * 1024,
  max_snapshot_total_lines = 150000,

  -- Project detection is cached because walking parent directories repeatedly
  -- is wasteful, but the cache itself is also bounded.
  max_project_cache_entries = 500,

  -- These buffers are never counted.
  ignored_filetypes = {
    ["TelescopePrompt"] = true,
    ["alpha"] = true,
    ["dashboard"] = true,
    ["gitcommit"] = true,
    ["gitrebase"] = true,
    ["help"] = true,
    ["lazy"] = true,
    ["mason"] = true,
    ["netrw"] = true,
    ["neo-tree"] = true,
    ["notify"] = true,
    ["qf"] = true,
    ["toggleterm"] = true,
  },

  -- Lua patterns matched against full file paths.
  ignored_path_patterns = {
    "/%.git/",
    "/node_modules/",
  },
}

local language_names = {
  bash = "Bash",
  c = "C",
  cmake = "CMake",
  cpp = "C++",
  cs = "C#",
  css = "CSS",
  dart = "Dart",
  fish = "Fish",
  go = "Go",
  html = "HTML",
  java = "Java",
  javascript = "JavaScript",
  javascriptreact = "JavaScript React",
  json = "JSON",
  jsonc = "JSON with comments",
  kotlin = "Kotlin",
  lua = "Lua",
  markdown = "Markdown",
  php = "PHP",
  python = "Python",
  ruby = "Ruby",
  rust = "Rust",
  sh = "Shell",
  sql = "SQL",
  svelte = "Svelte",
  swift = "Swift",
  toml = "TOML",
  tsx = "TypeScript React",
  typescript = "TypeScript",
  typescriptreact = "TypeScript React",
  vim = "Vim script",
  vue = "Vue",
  xml = "XML",
  yaml = "YAML",
  zsh = "Zsh",
}

local state = {
  started = false,
  shutting_down = false,
  manually_paused = false,
  focused = true,
  current_buf = nil,
  current_buffer_entered_ns = nil,
  last_activity_ns = nil,
  last_tick_ns = nil,
  last_flush_time = os.time(),
  timer = nil,
  snapshots = {},
  snapshot_skips = {},
  snapshot_warnings = {},
  project_cache = {},
  project_cache_size = 0,
  data = nil,
  pending = nil,
  dirty = false,
  persistence_error_shown = false,
}

local tick
local flush

local function utc_timestamp()
  return os.date("!%Y-%m-%dT%H:%M:%SZ")
end

local function round_hundredths(value)
  return math.floor((value * 100) + 0.5) / 100
end

local function new_data(include_metadata)
  local data = {
    version = VERSION,
    days = {},
  }

  if include_metadata then
    data.created_at = utc_timestamp()
    data.updated_at = utc_timestamp()
  end

  return data
end

local function number_or_zero(value)
  return type(value) == "number" and value or 0
end

local function ensure_day(data, date_key)
  data.days = type(data.days) == "table" and data.days or {}

  local day = data.days[date_key]
  if type(day) ~= "table" then
    day = {}
    data.days[date_key] = day
  end

  day.seconds = number_or_zero(day.seconds)
  day.lines_added = number_or_zero(day.lines_added)
  day.lines_removed = number_or_zero(day.lines_removed)
  day.files = type(day.files) == "table" and day.files or {}
  day.languages = type(day.languages) == "table" and day.languages or {}

  return day
end

local function ensure_file(day, path, language, project)
  local file = day.files[path]
  if type(file) ~= "table" then
    file = {}
    day.files[path] = file
  end

  file.language = language or file.language or "unknown"
  file.seconds = number_or_zero(file.seconds)
  file.lines_added = number_or_zero(file.lines_added)
  file.lines_removed = number_or_zero(file.lines_removed)
  file.writes = number_or_zero(file.writes)

  if project then
    file.project_key = project.key
    file.project_name = project.name
    file.project_root = project.root
  end

  return file
end

local function ensure_language(day, language)
  local entry = day.languages[language]
  if type(entry) ~= "table" then
    entry = {}
    day.languages[language] = entry
  end

  entry.seconds = number_or_zero(entry.seconds)
  entry.lines_added = number_or_zero(entry.lines_added)
  entry.lines_removed = number_or_zero(entry.lines_removed)
  entry.files = type(entry.files) == "table" and entry.files or {}

  return entry
end

local function normalize_data(data)
  if type(data) ~= "table" then
    return nil, "the root value is not an object"
  end

  if data.version ~= nil then
    local data_version = tonumber(data.version)
    if not data_version then
      return nil, "the data version is invalid"
    end
    if data_version > VERSION then
      return nil, "the file was created by a newer coding timer version"
    end
  end

  data.version = VERSION
  data.created_at = data.created_at or utc_timestamp()
  data.updated_at = data.updated_at or utc_timestamp()
  data.days = type(data.days) == "table" and data.days or {}

  for date_key, _ in pairs(data.days) do
    ensure_day(data, date_key)
  end

  return data
end

local function read_all(path)
  local file, open_error = io.open(path, "r")
  if not file then
    if not uv.fs_stat(path) then
      return nil, nil
    end
    return nil, open_error or "could not open the file"
  end

  local content = file:read("*a")
  file:close()
  return content, nil
end

local function load_data(path)
  local content, read_error = read_all(path)
  if read_error then
    return nil, read_error
  end

  if not content or content:match("^%s*$") then
    return new_data(true), nil
  end

  local ok, decoded = pcall(vim.json.decode, content)
  if not ok then
    return nil, "invalid JSON: " .. tostring(decoded)
  end

  return normalize_data(decoded)
end

-- vim.json.encode creates valid compact JSON. This formatter only adds
-- whitespace, which keeps the data file readable without changing its values.
local function pretty_json(encoded)
  local output = {}
  local indent = 0
  local in_string = false
  local escaped = false
  local length = #encoded

  local function add(value)
    output[#output + 1] = value
  end

  local function add_indent()
    add(string.rep("  ", indent))
  end

  for index = 1, length do
    local char = encoded:sub(index, index)

    if in_string then
      add(char)
      if escaped then
        escaped = false
      elseif char == "\\" then
        escaped = true
      elseif char == '"' then
        in_string = false
      end
    elseif char == '"' then
      in_string = true
      add(char)
    elseif char == "{" or char == "[" then
      add(char)
      local closing = char == "{" and "}" or "]"
      if encoded:sub(index + 1, index + 1) ~= closing then
        indent = indent + 1
        add("\n")
        add_indent()
      end
    elseif char == "}" or char == "]" then
      local opening = char == "}" and "{" or "["
      if encoded:sub(index - 1, index - 1) ~= opening then
        indent = math.max(indent - 1, 0)
        add("\n")
        add_indent()
      end
      add(char)
    elseif char == "," then
      add(",\n")
      add_indent()
    elseif char == ":" then
      add(": ")
    elseif not char:match("%s") then
      add(char)
    end
  end

  return table.concat(output)
end

local function parent_directory(path)
  if vim.fs and vim.fs.dirname then
    return vim.fs.dirname(path)
  end
  return vim.fn.fnamemodify(path, ":h")
end

local function write_data_atomic(path, data)
  local directory = parent_directory(path)
  if vim.fn.isdirectory(directory) == 0 then
    local made = vim.fn.mkdir(directory, "p")
    if made == 0 and vim.fn.isdirectory(directory) == 0 then
      return false, "could not create " .. directory
    end
  end

  data.version = VERSION
  data.updated_at = utc_timestamp()

  local ok, encoded = pcall(vim.json.encode, data)
  if not ok then
    return false, "could not encode statistics: " .. tostring(encoded)
  end

  local pid = uv.os_getpid and uv.os_getpid() or 0
  local temporary = string.format("%s.tmp.%s.%s", path, pid, uv.hrtime())
  local file, open_error = io.open(temporary, "w")
  if not file then
    return false, open_error or "could not create a temporary data file"
  end

  local wrote, write_error = file:write(pretty_json(encoded), "\n")
  file:flush()
  file:close()

  if not wrote then
    uv.fs_unlink(temporary)
    return false, write_error or "could not write statistics"
  end

  local renamed, rename_error = uv.fs_rename(temporary, path)
  if not renamed then
    uv.fs_unlink(temporary)
    return false, rename_error or "could not replace the data file"
  end

  return true, nil
end

local function acquire_lock()
  local directory = parent_directory(config.data_file)
  if vim.fn.isdirectory(directory) == 0 then
    vim.fn.mkdir(directory, "p")
  end

  local lock_path = config.data_file .. ".lock"
  local made, lock_error = uv.fs_mkdir(lock_path, 448)
  if made then
    return lock_path, nil
  end

  local stat = uv.fs_stat(lock_path)
  local modified = stat and stat.mtime and stat.mtime.sec or os.time()
  if stat and os.time() - modified > 15 then
    uv.fs_rmdir(lock_path)
    made, lock_error = uv.fs_mkdir(lock_path, 448)
    if made then
      return lock_path, nil
    end
  end

  return nil, lock_error or "the statistics file is busy"
end

local function release_lock(lock_path)
  if lock_path then
    uv.fs_rmdir(lock_path)
  end
end

local function normalize_path(path)
  if not path or path == "" then
    return nil
  end
  if vim.fs and vim.fs.normalize then
    return vim.fs.normalize(path)
  end
  return vim.fn.fnamemodify(path, ":p")
end

local function comparable_path(path)
  local normalized = normalize_path(path)
  if not normalized then
    return nil
  end
  return normalized:gsub("\\", "/"):gsub("/+$", "")
end

local function path_is_inside(path, directory)
  local comparable_file = comparable_path(path)
  local comparable_directory = comparable_path(directory)
  if not comparable_file or not comparable_directory or comparable_directory == "" then
    return false
  end
  return comparable_file == comparable_directory
    or comparable_file:sub(1, #comparable_directory + 1) == comparable_directory .. "/"
end

local function path_basename(path)
  if vim.fs and vim.fs.basename then
    return vim.fs.basename(path)
  end
  return path:gsub("[\\/]+$", ""):match("([^\\/]+)$") or path
end

local function flattened_project_markers()
  local markers = {}
  for _, item in ipairs(config.project_markers) do
    if type(item) == "table" then
      for _, marker in ipairs(item) do
        markers[#markers + 1] = marker
      end
    else
      markers[#markers + 1] = item
    end
  end
  return markers
end

local function is_project_marker(path)
  local basename = path_basename(path)
  for _, marker in ipairs(flattened_project_markers()) do
    if basename == marker then
      return true
    end
  end
  return false
end

local function clear_project_cache()
  state.project_cache = {}
  state.project_cache_size = 0
end

local function cache_project(path, project)
  if not state.project_cache[path] then
    if state.project_cache_size >= config.max_project_cache_entries then
      clear_project_cache()
    end
    state.project_cache_size = state.project_cache_size + 1
  end
  state.project_cache[path] = project
end

local function remove_cached_project(path)
  if path and state.project_cache[path] then
    state.project_cache[path] = nil
    state.project_cache_size = math.max(0, state.project_cache_size - 1)
  end
end

local function project_for_path(path)
  path = normalize_path(path)
  if not path then
    return {
      key = "__standalone__",
      name = "Standalone files",
      root = nil,
    }
  end

  local cached = state.project_cache[path]
  if cached then
    return cached
  end

  local root
  if vim.fs and vim.fs.root then
    local ok, detected = pcall(vim.fs.root, path, config.project_markers)
    if not ok then
      ok, detected = pcall(vim.fs.root, path, flattened_project_markers())
    end
    if ok then
      root = detected
    end
  end

  root = normalize_path(root)
  if not root then
    local cwd = normalize_path(vim.fn.getcwd())
    local home = normalize_path(uv.os_homedir and uv.os_homedir() or vim.env.HOME)
    local comparable_cwd = comparable_path(cwd)
    if
      cwd
      and path_is_inside(path, cwd)
      and comparable_cwd ~= comparable_path(home)
      and comparable_cwd ~= ""
      and comparable_cwd ~= "/"
    then
      root = cwd
    end
  end

  local project
  if root then
    project = {
      key = root,
      name = path_basename(root),
      root = root,
    }
  else
    project = {
      key = "__standalone__",
      name = "Standalone files",
      root = nil,
    }
  end

  cache_project(path, project)
  return project
end

local function project_from_file(path, file)
  if type(file) == "table" and file.project_key and file.project_name then
    return {
      key = file.project_key,
      name = file.project_name,
      root = file.project_root,
    }
  end
  return project_for_path(path)
end

local function merge_data(base, extra)
  for date_key, extra_day in pairs(extra.days or {}) do
    local day = ensure_day(base, date_key)
    day.seconds = round_hundredths(day.seconds + number_or_zero(extra_day.seconds))
    day.lines_added = day.lines_added + number_or_zero(extra_day.lines_added)
    day.lines_removed = day.lines_removed + number_or_zero(extra_day.lines_removed)

    for path, extra_file in pairs(extra_day.files or {}) do
      local project
      if extra_file.project_key and extra_file.project_name then
        project = {
          key = extra_file.project_key,
          name = extra_file.project_name,
          root = extra_file.project_root,
        }
      end
      local file = ensure_file(day, path, extra_file.language, project)
      file.seconds = round_hundredths(file.seconds + number_or_zero(extra_file.seconds))
      file.lines_added = file.lines_added + number_or_zero(extra_file.lines_added)
      file.lines_removed = file.lines_removed + number_or_zero(extra_file.lines_removed)
      file.writes = file.writes + number_or_zero(extra_file.writes)
    end

    for language, extra_language in pairs(extra_day.languages or {}) do
      local entry = ensure_language(day, language)
      entry.seconds = round_hundredths(entry.seconds + number_or_zero(extra_language.seconds))
      entry.lines_added = entry.lines_added + number_or_zero(extra_language.lines_added)
      entry.lines_removed = entry.lines_removed + number_or_zero(extra_language.lines_removed)

      for path, used in pairs(extra_language.files or {}) do
        if used then
          entry.files[path] = true
        end
      end
    end
  end

  return base
end

local function show_persistence_error(message)
  if state.persistence_error_shown then
    return
  end
  state.persistence_error_shown = true
  vim.notify("Coding Timer: " .. message, vim.log.levels.ERROR)
end

flush = function(force_message)
  if not state.dirty or not state.pending then
    return true
  end

  local lock_path, lock_error = acquire_lock()
  if not lock_path then
    if force_message then
      show_persistence_error(lock_error)
    end
    return false
  end

  local disk_data, load_error = load_data(config.data_file)
  if load_error then
    release_lock(lock_path)
    show_persistence_error("could not read stats.json. " .. load_error)
    return false
  end

  disk_data = disk_data or new_data(true)
  merge_data(disk_data, state.pending)

  local ok, write_error = write_data_atomic(config.data_file, disk_data)
  release_lock(lock_path)

  if not ok then
    show_persistence_error(write_error)
    return false
  end

  state.data = disk_data
  state.pending = new_data(false)
  state.dirty = false
  state.last_flush_time = os.time()
  state.persistence_error_shown = false
  return true
end

local function apply_time(data, date_key, path, language, project, seconds)
  local day = ensure_day(data, date_key)
  local file = ensure_file(day, path, language, project)
  local language_entry = ensure_language(day, language)

  day.seconds = round_hundredths(day.seconds + seconds)
  file.seconds = round_hundredths(file.seconds + seconds)
  language_entry.seconds = round_hundredths(language_entry.seconds + seconds)
  language_entry.files[path] = true
end

local function record_time(path, language, seconds)
  seconds = round_hundredths(seconds)
  if seconds <= 0 then
    return
  end

  local date_key = os.date("%Y-%m-%d")
  local project = project_for_path(path)
  apply_time(state.data, date_key, path, language, project, seconds)
  apply_time(state.pending, date_key, path, language, project, seconds)
  state.dirty = true
end

local function apply_edit(data, date_key, path, language, project, added, removed)
  local day = ensure_day(data, date_key)
  local file = ensure_file(day, path, language, project)
  local language_entry = ensure_language(day, language)

  day.lines_added = day.lines_added + added
  day.lines_removed = day.lines_removed + removed

  file.language = language
  file.lines_added = file.lines_added + added
  file.lines_removed = file.lines_removed + removed
  file.writes = file.writes + 1

  language_entry.lines_added = language_entry.lines_added + added
  language_entry.lines_removed = language_entry.lines_removed + removed
  language_entry.files[path] = true
end

local function record_edit(path, language, added, removed, force_write)
  if added == 0 and removed == 0 and not force_write then
    return
  end

  local date_key = os.date("%Y-%m-%d")
  local project = project_for_path(path)
  apply_edit(state.data, date_key, path, language, project, added, removed)
  apply_edit(state.pending, date_key, path, language, project, added, removed)
  state.dirty = true
end

local function valid_buffer(buf)
  return buf and api.nvim_buf_is_valid(buf) and api.nvim_buf_is_loaded(buf)
end

local function buffer_path(buf)
  if not valid_buffer(buf) then
    return nil
  end

  local name = api.nvim_buf_get_name(buf)
  if name == "" then
    return nil
  end

  if vim.fs and vim.fs.normalize then
    return vim.fs.normalize(name)
  end
  return vim.fn.fnamemodify(name, ":p")
end

local function buffer_language(buf, path)
  local filetype = vim.bo[buf].filetype
  if filetype ~= "" then
    return filetype
  end

  local extension = path:match("%.([^./\\]+)$")
  if extension and extension ~= "" then
    return extension:lower()
  end

  return "unknown"
end

local function is_trackable(buf)
  if not valid_buffer(buf) then
    return false
  end

  if vim.bo[buf].buftype ~= "" or not vim.bo[buf].modifiable then
    return false
  end

  local path = buffer_path(buf)
  if not path or path == config.data_file then
    return false
  end

  local filetype = vim.bo[buf].filetype
  if config.ignored_filetypes[filetype] then
    return false
  end

  for _, pattern in ipairs(config.ignored_path_patterns) do
    if path:match(pattern) then
      return false
    end
  end

  return true
end

-- Autocommands normally keep current_buf synchronized. Some terminal frontends
-- can miss or reorder focus/buffer events, so each timer tick verifies the
-- actual current buffer as a fallback.
local function sync_current_buffer(now)
  local actual_buf = api.nvim_get_current_buf()

  if not is_trackable(actual_buf) then
    local changed = state.current_buf ~= nil or state.last_activity_ns ~= nil
    state.current_buf = nil
    state.current_buffer_entered_ns = nil
    state.last_activity_ns = nil
    return changed
  end

  if state.current_buf ~= actual_buf or not state.last_activity_ns then
    local changed_buffers = state.current_buf ~= actual_buf
    state.current_buf = actual_buf
    if changed_buffers or not state.current_buffer_entered_ns then
      state.current_buffer_entered_ns = now or uv.hrtime()
    end
    state.last_activity_ns = now or uv.hrtime()
    return true
  end

  return false
end

local function buffer_lines(buf)
  local ok, lines = pcall(api.nvim_buf_get_lines, buf, 0, -1, false)
  if not ok then
    return nil
  end

  -- Neovim represents a completely empty buffer as one empty line. Treat it
  -- as zero lines so saving a new empty file does not count as an addition.
  if #lines == 1 and lines[1] == "" then
    return {}
  end

  return lines
end

local function snapshot_eligibility(buf, path)
  if vim.b[buf].large_file then
    return false, "large-file mode is active"
  end

  local ok, line_count = pcall(api.nvim_buf_line_count, buf)
  if not ok then
    return false, "the buffer line count is unavailable"
  end
  if line_count > config.max_snapshot_lines then
    return false, string.format("more than %d lines", config.max_snapshot_lines)
  end

  local bytes = 0
  local stat = path and uv.fs_stat(path) or nil
  if stat and stat.size then
    bytes = stat.size
  end

  local offset_ok, buffer_bytes = pcall(api.nvim_buf_get_offset, buf, line_count)
  if offset_ok and type(buffer_bytes) == "number" and buffer_bytes >= 0 then
    bytes = math.max(bytes, buffer_bytes)
  end

  if bytes > config.max_snapshot_bytes then
    return false, string.format("larger than %d KiB", math.floor(config.max_snapshot_bytes / 1024))
  end

  return true, nil, bytes
end

local function warn_snapshot_skip(path, reason)
  local warning_key = path .. "\0" .. reason
  if state.snapshot_warnings[warning_key] then
    return
  end
  state.snapshot_warnings[warning_key] = true

  vim.schedule(function()
    vim.notify(
      string.format(
        "Coding Timer: line tracking skipped for %s because it is %s. Time and project tracking continue.",
        vim.fn.fnamemodify(path, ":~:."),
        reason
      ),
      vim.log.levels.WARN
    )
  end)
end

local function remember_snapshot_skip(buf, path, reason, warn)
  state.snapshots[buf] = nil
  state.snapshot_skips[buf] = {
    path = path,
    reason = reason,
    changedtick = api.nvim_buf_get_changedtick(buf),
  }
  if warn then
    warn_snapshot_skip(path, reason)
  end
end

local function trim_snapshots(keep_buf)
  local snapshots = {}
  local total_bytes = 0
  local total_lines = 0
  for buf, snapshot in pairs(state.snapshots) do
    snapshots[#snapshots + 1] = {
      buf = buf,
      snapshot = snapshot,
    }
    total_bytes = total_bytes + number_or_zero(snapshot.bytes)
    total_lines = total_lines + number_or_zero(snapshot.line_count)
  end

  local snapshot_count = #snapshots
  if
    snapshot_count <= config.max_snapshot_files
    and total_bytes <= config.max_snapshot_total_bytes
    and total_lines <= config.max_snapshot_total_lines
  then
    return
  end

  table.sort(snapshots, function(left, right)
    return number_or_zero(left.snapshot.last_used_ns) < number_or_zero(right.snapshot.last_used_ns)
  end)

  local current_buf = api.nvim_get_current_buf()
  for _, item in ipairs(snapshots) do
    if
      snapshot_count <= config.max_snapshot_files
      and total_bytes <= config.max_snapshot_total_bytes
      and total_lines <= config.max_snapshot_total_lines
    then
      break
    end
    if item.buf ~= keep_buf and item.buf ~= current_buf then
      state.snapshots[item.buf] = nil
      state.snapshot_skips[item.buf] = {
        path = item.snapshot.path,
        reason = "evicted by the snapshot budget",
        changedtick = item.snapshot.changedtick,
      }
      snapshot_count = snapshot_count - 1
      total_bytes = total_bytes - number_or_zero(item.snapshot.bytes)
      total_lines = total_lines - number_or_zero(item.snapshot.line_count)
    end
  end
end

local function store_snapshot(buf, path, lines, bytes)
  state.snapshots[buf] = {
    path = path,
    lines = lines,
    bytes = bytes or 0,
    line_count = #lines,
    changedtick = api.nvim_buf_get_changedtick(buf),
    last_used_ns = uv.hrtime(),
  }
  state.snapshot_skips[buf] = nil
  trim_snapshots(buf)
end

local function touch_snapshot(buf)
  local snapshot = state.snapshots[buf]
  if snapshot then
    snapshot.last_used_ns = uv.hrtime()
  end
end

local function snapshot_buffer(buf, new_file)
  if not is_trackable(buf) then
    state.snapshots[buf] = nil
    state.snapshot_skips[buf] = nil
    return
  end

  local path = buffer_path(buf)
  local allowed, reason, bytes = snapshot_eligibility(buf, path)
  if not allowed then
    remember_snapshot_skip(buf, path, reason, not vim.b[buf].large_file)
    return
  end

  local lines = new_file and {} or buffer_lines(buf)
  if not lines then
    return
  end

  store_snapshot(buf, path, lines, new_file and 0 or bytes)
end

local function lines_to_text(lines)
  if #lines == 0 then
    return ""
  end
  return table.concat(lines, "\n") .. "\n"
end

local function count_line_changes(old_lines, new_lines)
  local old_text = lines_to_text(old_lines)
  local new_text = lines_to_text(new_lines)
  if old_text == new_text then
    return 0, 0
  end

  local ok, hunks = pcall(vim.diff, old_text, new_text, {
    algorithm = "histogram",
    result_type = "indices",
  })

  if not ok or type(hunks) ~= "table" then
    -- This fallback is only used if vim.diff unexpectedly fails.
    local common = math.min(#old_lines, #new_lines)
    local changed = 0
    for index = 1, common do
      if old_lines[index] ~= new_lines[index] then
        changed = changed + 1
      end
    end
    return (#new_lines - common) + changed, (#old_lines - common) + changed
  end

  local added = 0
  local removed = 0
  for _, hunk in ipairs(hunks) do
    removed = removed + number_or_zero(hunk[2])
    added = added + number_or_zero(hunk[4])
  end

  return added, removed
end

local function handle_write(buf)
  if not is_trackable(buf) then
    return
  end

  local path = buffer_path(buf)
  if not path then
    return
  end

  if is_project_marker(path) then
    clear_project_cache()
  end

  local allowed, reason, bytes = snapshot_eligibility(buf, path)
  if not allowed then
    local previous = state.snapshot_skips[buf] or state.snapshots[buf]
    local previous_tick = previous and previous.changedtick
    local current_tick = api.nvim_buf_get_changedtick(buf)
    if previous_tick and current_tick ~= previous_tick then
      record_edit(path, buffer_language(buf, path), 0, 0, true)
    end
    remember_snapshot_skip(buf, path, reason, not vim.b[buf].large_file)
    if state.dirty then
      flush(false)
    end
    return
  end

  local current_lines = buffer_lines(buf)
  if not current_lines then
    return
  end

  local snapshot = state.snapshots[buf]
  if not snapshot then
    local skipped = state.snapshot_skips[buf]
    local current_tick = api.nvim_buf_get_changedtick(buf)
    if skipped and skipped.changedtick and current_tick ~= skipped.changedtick then
      record_edit(path, buffer_language(buf, path), 0, 0, true)
    end
    store_snapshot(buf, path, current_lines, bytes)
    if state.dirty then
      flush(false)
    end
    return
  end

  local added, removed = count_line_changes(snapshot.lines, current_lines)
  local language = buffer_language(buf, path)
  record_edit(path, language, added, removed)

  store_snapshot(buf, path, current_lines, bytes)

  if state.dirty then
    flush(false)
  end
end

local function maybe_flush()
  if state.dirty and os.time() - state.last_flush_time >= config.save_interval_seconds then
    flush(false)
  end
end

tick = function(skip_buffer_sync)
  if not state.started or state.shutting_down then
    return
  end

  local now = uv.hrtime()
  local buffer_changed = not skip_buffer_sync and sync_current_buffer(now)
  local previous = buffer_changed and now or state.last_tick_ns or now
  state.last_tick_ns = now

  if not state.manually_paused and state.focused and is_trackable(state.current_buf) then
    local last_activity = state.last_activity_ns
    if last_activity then
      local idle_limit_ns = config.idle_timeout_seconds * NS_PER_SECOND
      local active_until = last_activity + idle_limit_ns
      local active_end = math.min(now, active_until)
      local entered_at = state.current_buffer_entered_ns or now
      local counting_starts_at = entered_at + (config.minimum_file_seconds * NS_PER_SECOND)
      local count_from = math.max(previous, counting_starts_at)

      if active_end > count_from then
        local seconds = (active_end - count_from) / NS_PER_SECOND
        local path = buffer_path(state.current_buf)
        if path then
          record_time(path, buffer_language(state.current_buf, path), seconds)
        end
      end
    end
  end

  maybe_flush()
end

local function mark_activity(buf)
  if state.shutting_down then
    return
  end

  local now = uv.hrtime()
  local switching_buffers = state.current_buf ~= buf
  local returning_from_idle = state.last_activity_ns
    and now - state.last_activity_ns > config.idle_timeout_seconds * NS_PER_SECOND

  if switching_buffers or returning_from_idle or not state.last_activity_ns then
    -- BufEnter already changed Neovim's current buffer. Skip the polling
    -- fallback here so elapsed time is still assigned to the previous buffer.
    tick(true)
    state.last_tick_ns = now
  end

  if is_trackable(buf) then
    state.current_buf = buf
    if switching_buffers or not state.current_buffer_entered_ns then
      state.current_buffer_entered_ns = now
    end
    state.last_activity_ns = now
  else
    state.current_buf = nil
    state.current_buffer_entered_ns = nil
    state.last_activity_ns = nil
  end
end

local function pause()
  if state.manually_paused then
    return
  end
  tick()
  state.manually_paused = true
  vim.notify("Coding Timer paused", vim.log.levels.INFO)
end

local function resume()
  if not state.manually_paused then
    return
  end

  state.manually_paused = false
  state.last_tick_ns = uv.hrtime()
  mark_activity(api.nvim_get_current_buf())
  vim.notify("Coding Timer resumed", vim.log.levels.INFO)
end

local function current_status()
  if state.manually_paused then
    return "Paused"
  end
  if not state.focused then
    return "Unfocused"
  end
  if not is_trackable(state.current_buf) or not state.last_activity_ns then
    return "Waiting for a code file"
  end

  if state.current_buffer_entered_ns then
    local time_in_file = (uv.hrtime() - state.current_buffer_entered_ns) / NS_PER_SECOND
    if time_in_file < config.minimum_file_seconds then
      local remaining = math.ceil(config.minimum_file_seconds - time_in_file)
      return string.format("Starting in %ds", remaining)
    end
  end

  local idle_seconds = (uv.hrtime() - state.last_activity_ns) / NS_PER_SECOND
  if idle_seconds > config.idle_timeout_seconds then
    return "Idle"
  end
  return "Active"
end

local function date_at_offset(offset)
  local now = os.date("*t")
  now.day = now.day + offset
  now.hour = 12
  now.min = 0
  now.sec = 0
  return os.time(now)
end

local function date_key_at_offset(offset)
  return os.date("%Y-%m-%d", date_at_offset(offset))
end

local function current_week_keys()
  local weekday = tonumber(os.date("%w"))
  local days_since_monday = (weekday + 6) % 7
  local keys = {}

  for offset = -days_since_monday, 0 do
    keys[#keys + 1] = date_key_at_offset(offset)
  end

  return keys
end

local function all_date_keys()
  local keys = {}
  for date_key, _ in pairs(state.data.days or {}) do
    keys[#keys + 1] = date_key
  end
  table.sort(keys)
  return keys
end

local function aggregate(date_keys)
  local result = {
    seconds = 0,
    lines_added = 0,
    lines_removed = 0,
    files = {},
    languages = {},
    projects = {},
  }

  for _, date_key in ipairs(date_keys) do
    local day = state.data.days[date_key]
    if type(day) == "table" then
      result.seconds = result.seconds + number_or_zero(day.seconds)
      result.lines_added = result.lines_added + number_or_zero(day.lines_added)
      result.lines_removed = result.lines_removed + number_or_zero(day.lines_removed)

      for path, day_file in pairs(day.files or {}) do
        local project = project_from_file(path, day_file)
        local file = result.files[path]
        if not file then
          file = {
            language = day_file.language or "unknown",
            project_key = project.key,
            project_name = project.name,
            project_root = project.root,
            seconds = 0,
            lines_added = 0,
            lines_removed = 0,
            writes = 0,
          }
          result.files[path] = file
        end

        file.language = day_file.language or file.language
        file.seconds = file.seconds + number_or_zero(day_file.seconds)
        file.lines_added = file.lines_added + number_or_zero(day_file.lines_added)
        file.lines_removed = file.lines_removed + number_or_zero(day_file.lines_removed)
        file.writes = file.writes + number_or_zero(day_file.writes)

        local project_entry = result.projects[project.key]
        if not project_entry then
          project_entry = {
            key = project.key,
            name = project.name,
            root = project.root,
            seconds = 0,
            lines_added = 0,
            lines_removed = 0,
            files = {},
            edited_files = {},
            languages = {},
          }
          result.projects[project.key] = project_entry
        end

        project_entry.seconds = project_entry.seconds + number_or_zero(day_file.seconds)
        project_entry.lines_added = project_entry.lines_added + number_or_zero(day_file.lines_added)
        project_entry.lines_removed = project_entry.lines_removed
          + number_or_zero(day_file.lines_removed)
        project_entry.files[path] = true
        if number_or_zero(day_file.writes) > 0 then
          project_entry.edited_files[path] = true
        end
        project_entry.languages[day_file.language or "unknown"] = true
      end

      for language, day_language in pairs(day.languages or {}) do
        local entry = result.languages[language]
        if not entry then
          entry = {
            seconds = 0,
            lines_added = 0,
            lines_removed = 0,
            files = {},
          }
          result.languages[language] = entry
        end

        entry.seconds = entry.seconds + number_or_zero(day_language.seconds)
        entry.lines_added = entry.lines_added + number_or_zero(day_language.lines_added)
        entry.lines_removed = entry.lines_removed + number_or_zero(day_language.lines_removed)
        for path, used in pairs(day_language.files or {}) do
          if used then
            entry.files[path] = true
          end
        end
      end
    end
  end

  return result
end

local function count_edited_files(summary)
  local count = 0
  for _, file in pairs(summary.files) do
    if number_or_zero(file.writes) > 0 then
      count = count + 1
    end
  end
  return count
end

local function count_keys(values)
  local count = 0
  for _, _ in pairs(values or {}) do
    count = count + 1
  end
  return count
end

local function format_duration(seconds)
  seconds = math.max(0, math.floor(number_or_zero(seconds) + 0.5))
  local hours = math.floor(seconds / 3600)
  local minutes = math.floor((seconds % 3600) / 60)
  local remaining = seconds % 60

  if hours > 0 then
    return string.format("%dh %02dm", hours, minutes)
  end
  if minutes > 0 then
    return string.format("%dm %02ds", minutes, remaining)
  end
  return string.format("%ds", remaining)
end

local function display_language(language)
  if language_names[language] then
    return language_names[language]
  end
  return language:gsub("^%l", string.upper)
end

local function language_summary(summary, limit)
  local values = {}
  for language, entry in pairs(summary.languages) do
    values[#values + 1] = {
      language = language,
      seconds = number_or_zero(entry.seconds),
      changes = number_or_zero(entry.lines_added) + number_or_zero(entry.lines_removed),
    }
  end

  table.sort(values, function(left, right)
    if left.seconds == right.seconds then
      return left.changes > right.changes
    end
    return left.seconds > right.seconds
  end)

  local parts = {}
  for index = 1, math.min(#values, limit or 4) do
    local item = values[index]
    local amount = item.seconds > 0 and format_duration(item.seconds)
      or string.format("%d lines", item.changes)
    parts[#parts + 1] = string.format("%s %s", display_language(item.language), amount)
  end

  return #parts > 0 and table.concat(parts, ", ") or "None yet"
end

local function short_path(path)
  local shortened = vim.fn.fnamemodify(path, ":~:.")
  return shortened ~= "" and shortened or path
end

local function add_summary(lines, title, summary)
  lines[#lines + 1] = title
  lines[#lines + 1] = string.format("  %-16s %s", "Time coded", format_duration(summary.seconds))
  lines[#lines + 1] = string.format("  %-16s %d", "Files edited", count_edited_files(summary))
  lines[#lines + 1] = string.format("  %-16s %d", "Projects", count_keys(summary.projects))
  lines[#lines + 1] =
    string.format("  %-16s +%d  -%d", "Saved lines", summary.lines_added, summary.lines_removed)
  lines[#lines + 1] = string.format("  %-16s %s", "Languages", language_summary(summary, 5))
end

local function parse_date(date_key)
  local year, month, day = date_key:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  if not year then
    return nil
  end
  return os.time({
    year = tonumber(year),
    month = tonumber(month),
    day = tonumber(day),
    hour = 12,
  })
end

local function friendly_date(date_key, include_weekday)
  local timestamp = parse_date(date_key)
  if not timestamp then
    return date_key
  end
  return os.date(include_weekday and "%a %b %d" or "%b %d", timestamp)
end

local function add_daily_breakdown(lines, date_keys)
  lines[#lines + 1] = ""
  lines[#lines + 1] = "DAILY BREAKDOWN"

  for _, date_key in ipairs(date_keys) do
    local summary = aggregate({ date_key })
    lines[#lines + 1] = string.format(
      "  %-12s  %-9s  %2d files  +%-5d -%d",
      friendly_date(date_key, true),
      format_duration(summary.seconds),
      count_edited_files(summary),
      summary.lines_added,
      summary.lines_removed
    )
  end
end

local function add_projects(lines, summary)
  local projects = {}
  for _, project in pairs(summary.projects or {}) do
    projects[#projects + 1] = project
  end

  table.sort(projects, function(left, right)
    if left.seconds == right.seconds then
      local left_changes = left.lines_added + left.lines_removed
      local right_changes = right.lines_added + right.lines_removed
      if left_changes == right_changes then
        return left.name:lower() < right.name:lower()
      end
      return left_changes > right_changes
    end
    return left.seconds > right.seconds
  end)

  if #projects == 0 then
    return
  end

  lines[#lines + 1] = ""
  lines[#lines + 1] = "PROJECTS"
  for index = 1, math.min(#projects, 5) do
    local project = projects[index]
    lines[#lines + 1] = string.format(
      "  %d. %-28s %-9s  %d files  +%d -%d",
      index,
      project.name,
      format_duration(project.seconds),
      count_keys(project.edited_files),
      project.lines_added,
      project.lines_removed
    )
    if project.root then
      lines[#lines + 1] = "     " .. short_path(project.root)
    end
  end
end

local function add_top_files(lines, summary)
  local files = {}
  for path, file in pairs(summary.files) do
    files[#files + 1] = {
      path = path,
      seconds = number_or_zero(file.seconds),
      changes = number_or_zero(file.lines_added) + number_or_zero(file.lines_removed),
    }
  end

  table.sort(files, function(left, right)
    if left.seconds == right.seconds then
      return left.changes > right.changes
    end
    return left.seconds > right.seconds
  end)

  if #files == 0 then
    return
  end

  lines[#lines + 1] = ""
  lines[#lines + 1] = "TOP FILES"
  for index = 1, math.min(#files, 5) do
    local file = files[index]
    lines[#lines + 1] =
      string.format("  %d. %-42s %s", index, short_path(file.path), format_duration(file.seconds))
  end
end

local function build_report(period)
  local today_key = os.date("%Y-%m-%d")
  local today = aggregate({ today_key })
  local lines = {
    "CODING TIMER",
    "Status: " .. current_status(),
    "Installed: " .. config.install_date,
    "",
  }

  if period == "today" then
    add_summary(lines, "TODAY · " .. friendly_date(today_key, true), today)
    add_projects(lines, today)
    add_top_files(lines, today)
    return lines
  end

  if period == "all" then
    local keys = all_date_keys()
    local total = aggregate(keys)
    local range = #keys > 0
        and friendly_date(keys[1], false) .. " to " .. friendly_date(keys[#keys], false)
      or "No recorded dates"
    add_summary(lines, "ALL TIME · " .. range, total)
    add_projects(lines, total)
    add_top_files(lines, total)
    return lines
  end

  local week_keys = current_week_keys()
  local week = aggregate(week_keys)
  add_summary(lines, "TODAY · " .. friendly_date(today_key, true), today)
  lines[#lines + 1] = ""
  add_summary(
    lines,
    "THIS WEEK · "
      .. friendly_date(week_keys[1], false)
      .. " to "
      .. friendly_date(week_keys[#week_keys], false),
    week
  )
  add_daily_breakdown(lines, week_keys)
  add_projects(lines, week)
  add_top_files(lines, week)
  return lines
end

local function open_report(lines)
  local buffer = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  vim.bo[buffer].bufhidden = "wipe"
  vim.bo[buffer].filetype = "codingtimer"
  vim.bo[buffer].modifiable = false

  local longest = 0
  for _, line in ipairs(lines) do
    longest = math.max(longest, vim.fn.strdisplaywidth(line))
  end

  local available_width = math.max(vim.o.columns - 4, 1)
  local width = math.max(1, math.min(math.max(longest + 4, 30), available_width, 100))
  local height = math.max(1, math.min(#lines, vim.o.lines - 6))
  local row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1)
  local col = math.max(0, math.floor((vim.o.columns - width) / 2))

  local window = api.nvim_open_win(buffer, true, {
    relative = "editor",
    style = "minimal",
    border = "rounded",
    title = " Coding Timer ",
    title_pos = "center",
    width = width,
    height = height,
    row = row,
    col = col,
  })

  vim.wo[window].cursorline = true
  vim.wo[window].wrap = false

  local function close()
    if api.nvim_win_is_valid(window) then
      api.nvim_win_close(window, true)
    end
  end

  vim.keymap.set("n", "q", close, { buffer = buffer, silent = true, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buffer, silent = true, nowait = true })
end

local function show_stats(period)
  tick()
  flush(false)
  open_report(build_report(period or "week"))
end

local function open_data_file()
  tick()
  flush(true)
  if not uv.fs_stat(config.data_file) then
    local ok, write_error = write_data_atomic(config.data_file, state.data)
    if not ok then
      show_persistence_error(write_error)
      return
    end
  end
  vim.cmd("split " .. vim.fn.fnameescape(config.data_file))
end

local function current_project()
  local buf = api.nvim_get_current_buf()
  if not is_trackable(buf) then
    return nil
  end
  local path = buffer_path(buf)
  return path and project_for_path(path) or nil
end

local function format_bytes(bytes)
  if bytes >= 1024 * 1024 then
    return string.format("%.1f MiB", bytes / (1024 * 1024))
  end
  return string.format("%.1f KiB", bytes / 1024)
end

local function snapshot_memory_stats()
  local count = 0
  local bytes = 0
  local lines = 0
  for _, snapshot in pairs(state.snapshots) do
    count = count + 1
    bytes = bytes + number_or_zero(snapshot.bytes)
    lines = lines + number_or_zero(snapshot.line_count)
  end
  return count, bytes, lines, count_keys(state.snapshot_skips)
end

local function create_commands()
  api.nvim_create_user_command("CodingTimer", function()
    show_stats("week")
  end, { desc = "Show today's and this week's coding statistics", force = true })

  api.nvim_create_user_command("CodingStats", function(command)
    local period = command.args ~= "" and command.args or "week"
    show_stats(period)
  end, {
    nargs = "?",
    desc = "Show coding statistics for today, this week, or all time",
    complete = function()
      return { "today", "week", "all" }
    end,
    force = true,
  })

  api.nvim_create_user_command("CodingTimerToggle", function()
    if state.manually_paused then
      resume()
    else
      pause()
    end
  end, { desc = "Pause or resume the coding timer", force = true })

  api.nvim_create_user_command("CodingTimerStatus", function()
    tick()
    local today = aggregate({ os.date("%Y-%m-%d") })
    local project = current_project()
    local project_text = project and ", project " .. project.name or ""
    vim.notify(
      string.format(
        "Coding Timer: %s%s, today %s",
        current_status(),
        project_text,
        format_duration(today.seconds)
      ),
      vim.log.levels.INFO
    )
  end, { desc = "Show the coding timer status", force = true })

  api.nvim_create_user_command("CodingTimerData", open_data_file, {
    desc = "Open the coding timer JSON data file",
    force = true,
  })

  api.nvim_create_user_command("CodingTimerMemory", function()
    local count, bytes, lines, skipped = snapshot_memory_stats()
    vim.notify(
      string.format(
        "Coding Timer memory: %d/%d snapshots, %s/%s source, %d/%d lines, %d skipped",
        count,
        config.max_snapshot_files,
        format_bytes(bytes),
        format_bytes(config.max_snapshot_total_bytes),
        lines,
        config.max_snapshot_total_lines,
        skipped
      ),
      vim.log.levels.INFO
    )
  end, { desc = "Show coding timer snapshot memory usage", force = true })

  api.nvim_create_user_command("CodingTimerRefreshProjects", function()
    clear_project_cache()
    local project = current_project()
    vim.notify(
      "Coding Timer project cache refreshed"
        .. (project and ". Current project: " .. project.name or ""),
      vim.log.levels.INFO
    )
  end, { desc = "Refresh coding timer project detection", force = true })
end

local function create_autocommands()
  local group = api.nvim_create_augroup(GROUP_NAME, { clear = true })

  api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(event)
      snapshot_buffer(event.buf, false)
    end,
  })

  api.nvim_create_autocmd("BufNewFile", {
    group = group,
    callback = function(event)
      snapshot_buffer(event.buf, true)
    end,
  })

  api.nvim_create_autocmd({
    "BufEnter",
    "CursorMoved",
    "CursorMovedI",
    "InsertEnter",
    "TextChanged",
    "TextChangedI",
    "TextChangedP",
  }, {
    group = group,
    callback = function(event)
      -- Cursor movement is extremely frequent while scrolling. Large files
      -- still record activity through BufEnter, InsertEnter, and TextChanged,
      -- so skipping these two events avoids work without losing edit timing.
      if
        vim.b[event.buf].large_file
        and (event.event == "CursorMoved" or event.event == "CursorMovedI")
      then
        return
      end

      if state.snapshots[event.buf] then
        touch_snapshot(event.buf)
      elseif is_trackable(event.buf) then
        local skipped = state.snapshot_skips[event.buf]
        if not skipped or skipped.reason == "evicted by the snapshot budget" then
          snapshot_buffer(event.buf, false)
        end
      end
      mark_activity(event.buf)
    end,
  })

  api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(event)
      mark_activity(event.buf)
      handle_write(event.buf)
    end,
  })

  api.nvim_create_autocmd("FileType", {
    group = group,
    callback = function(event)
      if event.buf == api.nvim_get_current_buf() then
        mark_activity(event.buf)
      end
    end,
  })

  api.nvim_create_autocmd({ "BufUnload", "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(event)
      local tracked = state.snapshots[event.buf] or state.snapshot_skips[event.buf]
      if tracked and tracked.path then
        remove_cached_project(tracked.path)
      end
      state.snapshots[event.buf] = nil
      state.snapshot_skips[event.buf] = nil
      if state.current_buf == event.buf then
        tick()
        state.current_buf = nil
        state.current_buffer_entered_ns = nil
        state.last_activity_ns = nil
      end
    end,
  })

  api.nvim_create_autocmd("DirChanged", {
    group = group,
    callback = clear_project_cache,
  })

  api.nvim_create_autocmd("FocusLost", {
    group = group,
    callback = function()
      tick()
      state.focused = false
    end,
  })

  api.nvim_create_autocmd("FocusGained", {
    group = group,
    callback = function()
      state.focused = true
      state.last_tick_ns = uv.hrtime()
      mark_activity(api.nvim_get_current_buf())
    end,
  })

  pcall(api.nvim_create_autocmd, "VimSuspend", {
    group = group,
    callback = function()
      tick()
      state.focused = false
      flush(false)
    end,
  })

  pcall(api.nvim_create_autocmd, "VimResume", {
    group = group,
    callback = function()
      state.focused = true
      state.last_tick_ns = uv.hrtime()
      mark_activity(api.nvim_get_current_buf())
    end,
  })

  api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      tick()
      flush(true)
      state.shutting_down = true

      if state.timer and not state.timer:is_closing() then
        state.timer:stop()
        state.timer:close()
      end
    end,
  })
end

local function recover_corrupt_data(load_error)
  local stamp = os.date("%Y%m%d-%H%M%S")
  local backup = config.data_file .. ".corrupt-" .. stamp
  local moved = uv.fs_rename(config.data_file, backup)

  if moved then
    vim.schedule(function()
      vim.notify(
        "Coding Timer moved an unreadable data file to " .. backup .. ". " .. load_error,
        vim.log.levels.WARN
      )
    end)
  else
    vim.schedule(function()
      vim.notify("Coding Timer could not read its data file. " .. load_error, vim.log.levels.ERROR)
    end)
  end
end

local function start()
  local loaded, load_error = load_data(config.data_file)
  if load_error then
    recover_corrupt_data(load_error)
    loaded = new_data(true)
  end

  state.data = loaded or new_data(true)
  state.pending = new_data(false)
  state.started = true
  state.shutting_down = false
  state.focused = true
  state.last_tick_ns = uv.hrtime()
  state.last_flush_time = os.time()

  create_commands()
  create_autocommands()

  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      snapshot_buffer(buf, false)
    end
  end

  mark_activity(api.nvim_get_current_buf())

  state.timer = uv.new_timer()
  state.timer:start(
    config.update_interval_seconds * 1000,
    config.update_interval_seconds * 1000,
    vim.schedule_wrap(function()
      tick()
    end)
  )
end

start()
