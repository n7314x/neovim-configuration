if vim.g.loaded_projectstart == 1 then
  return
end
vim.g.loaded_projectstart = 1

local M = {}
local uv = vim.uv or vim.loop

local defaults = {
  cpp_standard = "cxx_std_20",
  cmake_minimum_version = "3.20",

  panel = {
    width = 0.38,
    minimum_width = 46,
    maximum_width = 62,
  },

  git = {
    enabled = true,
    initial_branch = "main",
  },

  keys = {
    close = "q",
    open = "o",
    restart = "r",
    help = "?",
  },
}

local config = vim.deepcopy(defaults)

local state = {
  busy = false,
  phase = "closed",
  source_win = nil,
  panel_win = nil,
  panel_buf = nil,
  base_dir = nil,
  project_name = nil,
  target_dir = nil,
  target_name = nil,
  steps = {},
  error_message = nil,
  last_project = nil,
  input_line = nil,
  input_prefix = "  │  ",
  input_value = "",
}

local namespace = vim.api.nvim_create_namespace("ProjectStart")

local step_definitions = {
  { id = "root", label = "Project folder" },
  { id = "src", label = "src/" },
  { id = "include", label = "include/" },
  { id = "main", label = "src/main.cpp" },
  { id = "cmake", label = "CMakeLists.txt" },
  { id = "gitignore", label = ".gitignore" },
  { id = "readme", label = "README.md" },
  { id = "style", label = "Formatting settings" },
  { id = "git", label = "Git repository" },
}

local status_icons = {
  pending = "○",
  running = "●",
  success = "✓",
  skipped = "−",
  warning = "!",
  error = "✗",
}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "ProjectStart" })
end

local function valid_window(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function valid_buffer(buf)
  return buf ~= nil and vim.api.nvim_buf_is_valid(buf)
end

local function window_in_current_tab(win)
  return valid_window(win)
    and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
end

local function display_path(path)
  if not path or path == "" then
    return ""
  end

  return vim.fn.fnamemodify(path, ":~")
end

local function stop_insert_mode()
  if vim.api.nvim_get_mode().mode:sub(1, 1) == "i" then
    pcall(vim.cmd, "stopinsert")
  end
end

local function define_highlights()
  local groups = {
    ProjectStartTitle = "Title",
    ProjectStartHeading = "Directory",
    ProjectStartMuted = "Comment",
    ProjectStartSuccess = "DiagnosticOk",
    ProjectStartWarning = "DiagnosticWarn",
    ProjectStartError = "DiagnosticError",
    ProjectStartActive = "DiagnosticInfo",
    ProjectStartKey = "Special",
    ProjectStartBorder = "FloatBorder",
    ProjectStartInput = "String",
  }

  for name, link in pairs(groups) do
    pcall(vim.api.nvim_set_hl, 0, name, {
      default = true,
      link = link,
    })
  end
end

local function apply_highlights(buf)
  if not valid_buffer(buf) then
    return
  end

  vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

  for index, line in ipairs(lines) do
    local group

    if line:find("PROJECTSTART", 1, true) then
      group = "ProjectStartTitle"
    elseif line:match("^  ✓") then
      group = "ProjectStartSuccess"
    elseif line:match("^  ✗") or line:match("^  Error:") then
      group = "ProjectStartError"
    elseif line:match("^  !") or line:match("^  Warning:") then
      group = "ProjectStartWarning"
    elseif line:match("^  ●") then
      group = "ProjectStartActive"
    elseif line:match("^  Location$")
      or line:match("^  Project$")
      or line:match("^  Created$")
      or line:match("^  Commands$")
      or line:match("^  Generated template$")
      or line:match("^  Tool check$")
      or line:match("^  Next$")
      or line:match("^  CREATE IN$")
      or line:match("^  PROJECT NAME$")
      or line:match("^  PROJECT SETUP$")
    then
      group = "ProjectStartHeading"
    elseif line:match("^  Enter")
      or line:match("^  o ")
      or line:match("^  r ")
      or line:match("^  q ")
      or line:match("^  %?")
    then
      group = "ProjectStartKey"
    elseif line:match("^  ╭")
      or line:match("^  ╰")
      or line:match("^  │")
    then
      group = "ProjectStartBorder"
    elseif line:match("^  ─") or line:match("^  Base directory:") then
      group = "ProjectStartMuted"
    end

    if group then
      pcall(
        vim.api.nvim_buf_add_highlight,
        buf,
        namespace,
        group,
        index - 1,
        0,
        -1
      )
    end
  end

  if state.phase == "prompt" and state.input_line then
    pcall(
      vim.api.nvim_buf_add_highlight,
      buf,
      namespace,
      "ProjectStartInput",
      state.input_line - 1,
      #state.input_prefix,
      -1
    )
  end
end

local function set_panel_lines(lines, keep_modifiable)
  if not valid_buffer(state.panel_buf) then
    return
  end

  vim.bo[state.panel_buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.panel_buf, 0, -1, false, lines)
  vim.bo[state.panel_buf].modified = false
  vim.bo[state.panel_buf].modifiable = keep_modifiable == true
  apply_highlights(state.panel_buf)
end

local function configure_panel_window(win)
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].foldcolumn = "0"
  vim.wo[win].wrap = false
  vim.wo[win].linebreak = false
  vim.wo[win].cursorline = false
  vim.wo[win].spell = false
  vim.wo[win].list = false
  vim.wo[win].winfixwidth = true
  vim.wo[win].colorcolumn = ""
  vim.wo[win].statusline = "%#Title# ProjectStart %=%#Comment# q: close "
end

local function close_panel(focus_source)
  stop_insert_mode()

  local source_win = state.source_win
  if valid_window(state.panel_win) then
    pcall(vim.api.nvim_win_close, state.panel_win, true)
  end

  state.panel_win = nil
  state.panel_buf = nil
  state.input_line = nil

  if not state.busy then
    state.phase = "closed"
  end

  if focus_source ~= false and window_in_current_tab(source_win) then
    pcall(vim.api.nvim_set_current_win, source_win)
  end
end

local function panel_width()
  local columns = vim.o.columns
  local width = math.floor(columns * config.panel.width)
  width = math.max(config.panel.minimum_width, width)
  width = math.min(config.panel.maximum_width, width)
  width = math.min(width, math.max(30, columns - 24))
  return width
end

local function find_source_window()
  local current = vim.api.nvim_get_current_win()
  if current ~= state.panel_win then
    return current
  end

  if window_in_current_tab(state.source_win) then
    return state.source_win
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if win ~= state.panel_win then
      return win
    end
  end

  return current
end

local function focus_prompt_input()
  if state.phase ~= "prompt"
    or not window_in_current_tab(state.panel_win)
    or not valid_buffer(state.panel_buf)
    or not state.input_line
  then
    return
  end

  local line = vim.api.nvim_buf_get_lines(
    state.panel_buf,
    state.input_line - 1,
    state.input_line,
    false
  )[1] or state.input_prefix

  vim.api.nvim_set_current_win(state.panel_win)
  vim.api.nvim_win_set_cursor(state.panel_win, {
    state.input_line,
    math.max(#state.input_prefix, #line),
  })
  vim.cmd("startinsert!")
end

local function read_prompt_input()
  if not valid_buffer(state.panel_buf) or not state.input_line then
    return state.input_value or ""
  end

  local line = vim.api.nvim_buf_get_lines(
    state.panel_buf,
    state.input_line - 1,
    state.input_line,
    false
  )[1] or ""

  if line:sub(1, #state.input_prefix) == state.input_prefix then
    return line:sub(#state.input_prefix + 1)
  end

  return vim.trim(line:gsub("^%s*│?%s*", "", 1))
end

local function set_panel_keymaps(buf)
  local options = {
    buffer = buf,
    silent = true,
    nowait = true,
  }

  vim.keymap.set("n", config.keys.close, function()
    close_panel(true)
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: close panel",
  }))

  vim.keymap.set("n", "<Esc>", function()
    close_panel(true)
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: close panel",
  }))

  vim.keymap.set("n", config.keys.open, function()
    M.open_last()
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: open created project",
  }))

  vim.keymap.set("n", "<CR>", function()
    if state.phase == "done" then
      M.open_last()
    elseif state.phase == "prompt" then
      focus_prompt_input()
    end
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: confirm or open project",
  }))

  for _, key in ipairs({ "i", "a", "I", "A" }) do
    vim.keymap.set("n", key, function()
      if state.phase == "prompt" then
        focus_prompt_input()
      end
    end, vim.tbl_extend("force", options, {
      desc = "ProjectStart: edit project name",
    }))
  end

  vim.keymap.set("n", config.keys.restart, function()
    if not state.busy then
      M.start()
    end
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: start another project",
  }))

  vim.keymap.set("n", config.keys.help, function()
    if not state.busy then
      M.help()
    end
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: show help",
  }))

  vim.keymap.set("i", "<Esc>", function()
    close_panel(true)
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: cancel",
  }))

  vim.keymap.set("i", "<CR>", function()
    if state.phase ~= "prompt" then
      return
    end

    local text = read_prompt_input()
    state.input_value = text
    stop_insert_mode()

    vim.schedule(function()
      if state.phase == "prompt" then
        M._accept_project_name(text)
      end
    end)
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: create project",
  }))

  vim.keymap.set("i", "<BS>", function()
    if state.phase == "prompt"
      and vim.api.nvim_get_current_win() == state.panel_win
    then
      local cursor = vim.api.nvim_win_get_cursor(state.panel_win)
      if cursor[1] == state.input_line and cursor[2] <= #state.input_prefix then
        return ""
      end
    end

    return "<BS>"
  end, vim.tbl_extend("force", options, {
    desc = "ProjectStart: edit project name",
    expr = true,
  }))
end

local function ensure_panel()
  if window_in_current_tab(state.panel_win) and valid_buffer(state.panel_buf) then
    vim.api.nvim_set_current_win(state.panel_win)
    configure_panel_window(state.panel_win)
    return state.panel_buf
  end

  state.source_win = find_source_window()

  local buf = vim.api.nvim_create_buf(false, true)
  state.panel_buf = buf

  pcall(vim.api.nvim_buf_set_name, buf, "ProjectStart://panel")
  vim.bo[buf].buflisted = false
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "projectstart"
  vim.bo[buf].undolevels = -1

  vim.cmd("botright " .. panel_width() .. "vsplit")
  local win = vim.api.nvim_get_current_win()
  state.panel_win = win
  vim.api.nvim_win_set_buf(win, buf)
  configure_panel_window(win)
  set_panel_keymaps(buf)

  return buf
end

local function prepare_static_panel(phase)
  ensure_panel()
  stop_insert_mode()

  if valid_buffer(state.panel_buf) then
    vim.bo[state.panel_buf].modifiable = true
    pcall(function()
      vim.bo[state.panel_buf].buftype = "nofile"
    end)
    vim.bo[state.panel_buf].modifiable = false
  end

  state.phase = phase
end

local function reset_steps()
  state.steps = {}

  for _, definition in ipairs(step_definitions) do
    table.insert(state.steps, {
      id = definition.id,
      label = definition.label,
      status = "pending",
      detail = nil,
    })
  end
end

local function set_step(id, status, detail)
  for _, step in ipairs(state.steps) do
    if step.id == id then
      step.status = status
      step.detail = detail
      break
    end
  end
end

local function render_progress()
  if not valid_buffer(state.panel_buf) then
    return
  end

  local lines = {
    "",
    "  PROJECTSTART",
    "  C++ project generator",
    "  ─────────────────────────────────────",
    "",
    "  Project",
    "  " .. (state.project_name or ""),
    "",
    "  Location",
    "  " .. display_path(state.target_dir),
    "",
  }

  if state.phase == "creating" then
    table.insert(lines, "  Creating")
  elseif state.phase == "done" then
    table.insert(lines, "  Created")
  else
    table.insert(lines, "  Progress")
  end

  table.insert(lines, "")

  for _, step in ipairs(state.steps) do
    local icon = status_icons[step.status] or status_icons.pending
    local line = "  " .. icon .. " " .. step.label
    if step.detail and step.detail ~= "" then
      line = line .. "  " .. step.detail
    end
    table.insert(lines, line)
  end

  if state.error_message then
    table.insert(lines, "")
    if state.phase == "done" then
      table.insert(lines, "  Warning: " .. state.error_message)
    else
      table.insert(lines, "  Error: " .. state.error_message)
    end
  end

  if state.phase == "done" then
    table.insert(lines, "")
    table.insert(lines, "  Next")
    table.insert(lines, "")
    table.insert(lines, "  Enter or o   Open src/main.cpp")
    table.insert(lines, "  r            Create another project")
    table.insert(lines, "  q            Close")
  elseif state.phase == "failed" then
    table.insert(lines, "")
    table.insert(lines, "  The partial folder was kept so no data")
    table.insert(lines, "  is deleted automatically.")
    table.insert(lines, "")
    table.insert(lines, "  r   Start again")
    table.insert(lines, "  q   Close")
  end

  set_panel_lines(lines, false)
  pcall(vim.cmd, "redraw")
end

local function render_prompt(error_message)
  local buf = ensure_panel()
  stop_insert_mode()
  state.phase = "prompt"
  state.error_message = error_message

  vim.bo[buf].modifiable = true
  vim.bo[buf].buftype = "nofile"

  local value = (state.input_value or ""):gsub("[\r\n]", " ")
  local width = panel_width()
  if valid_window(state.panel_win) then
    width = vim.api.nvim_win_get_width(state.panel_win)
  end
  local field_width = math.max(24, width - 6)
  local border = string.rep("─", field_width)

  local lines = {
    "",
    "  PROJECTSTART",
    "  Create a C++ project",
    "  ─────────────────────────────────────",
    "",
    "  CREATE IN",
    "  " .. display_path(state.base_dir),
    "",
    "  PROJECT NAME",
    "  ╭" .. border .. "╮",
    state.input_prefix .. value,
    "  ╰" .. border .. "╯",
    "  Enter  Create project     Esc  Cancel",
    "",
    "  PROJECT SETUP",
    "",
    "  ○  src/main.cpp",
    "  ○  include/",
    "  ○  CMake project",
    "  ○  Git repository on " .. config.git.initial_branch,
    "  ○  README and formatting files",
  }

  if error_message then
    table.insert(lines, "")
    table.insert(lines, "  ✗  " .. error_message)
  end

  state.input_line = 11
  set_panel_lines(lines, true)

  pcall(vim.api.nvim_buf_set_extmark, buf, namespace, state.input_line - 1, 0, {
    virt_text = { { "│", "ProjectStartBorder" } },
    virt_text_win_col = field_width + 3,
    hl_mode = "combine",
  })

  focus_prompt_input()
end

local function validate_project_name(raw_name)
  local name = vim.trim(raw_name or "")

  if name == "" then
    return nil, "Enter a project name."
  end

  if vim.fn.strchars(name) > 80 then
    return nil, "Use 80 characters or fewer."
  end

  if name == "." or name == ".." then
    return nil, "Choose a normal folder name."
  end

  if name:sub(1, 1) == "-" or name:sub(-1) == "." then
    return nil, "The name cannot begin with - or end with a dot."
  end

  if not name:match("^[%w][%w _%.%-]*$") then
    return nil, "Use letters, numbers, spaces, dots, _ or -."
  end

  local target = vim.fs.normalize(vim.fs.joinpath(state.base_dir, name))
  if uv.fs_stat(target) then
    return nil, "That folder already exists."
  end

  return name, nil
end

local function cmake_target_name(project_name)
  local name = project_name:lower()
  name = name:gsub("[^%w]+", "_")
  name = name:gsub("^_+", ""):gsub("_+$", "")

  if name == "" then
    name = "cpp_project"
  elseif name:match("^%d") then
    name = "app_" .. name
  end

  local reserved = {
    all = true,
    clean = true,
    help = true,
    install = true,
    package = true,
    test = true,
  }

  if reserved[name] then
    name = "app_" .. name
  end

  return name
end

local function generated_files(project_name, target_name)
  return {
    {
      step = "main",
      relative_path = "src/main.cpp",
      lines = {
        "#include <iostream>",
        "",
        "int main() {",
        '\tstd::cout << "Hello from ' .. project_name .. '!\\n";',
        "\treturn 0;",
        "}",
      },
    },
    {
      step = "cmake",
      relative_path = "CMakeLists.txt",
      lines = {
        "cmake_minimum_required(VERSION " .. config.cmake_minimum_version .. ")",
        "",
        "project(" .. target_name .. " VERSION 0.1.0 LANGUAGES CXX)",
        "",
        "set(CMAKE_EXPORT_COMPILE_COMMANDS ON)",
        "",
        "file(GLOB_RECURSE PROJECT_SOURCES CONFIGURE_DEPENDS",
        '    "${CMAKE_CURRENT_SOURCE_DIR}/src/*.cpp"',
        ")",
        "",
        "add_executable(${PROJECT_NAME} ${PROJECT_SOURCES})",
        "",
        "target_compile_features(${PROJECT_NAME} PRIVATE "
          .. config.cpp_standard
          .. ")",
        "",
        "target_include_directories(${PROJECT_NAME}",
        "    PRIVATE",
        '        "${CMAKE_CURRENT_SOURCE_DIR}/include"',
        ")",
        "",
        'if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")',
        "    target_compile_options(${PROJECT_NAME} PRIVATE",
        "        -Wall",
        "        -Wextra",
        "        -Wpedantic",
        "    )",
        "endif()",
      },
    },
    {
      step = "gitignore",
      relative_path = ".gitignore",
      lines = {
        "# Build directories",
        "build/",
        "out/",
        "bin/",
        "cmake-build-*/",
        "",
        "# CMake files generated in the project root",
        "/CMakeFiles/",
        "/CMakeCache.txt",
        "/cmake_install.cmake",
        "/compile_commands.json",
        "/Makefile",
        "",
        "# Compiler output",
        "*.o",
        "*.obj",
        "*.a",
        "*.so",
        "*.dylib",
        "*.dll",
        "*.exe",
        "*.out",
        "",
        "# Editor and operating-system files",
        ".idea/",
        ".vscode/",
        "*.swp",
        "*.swo",
        ".DS_Store",
      },
    },
    {
      step = "readme",
      relative_path = "README.md",
      lines = {
        "# " .. project_name,
        "",
        "A C++20 project generated with ProjectStart.",
        "",
        "## Project layout",
        "",
        "```text",
        project_name .. "/",
        "├── include/       Header files",
        "├── src/           C++ source files",
        "│   └── main.cpp",
        "├── CMakeLists.txt",
        "└── README.md",
        "```",
        "",
        "## Build with CMake",
        "",
        "```bash",
        "cmake -S . -B build",
        "cmake --build build",
        "./build/" .. target_name,
        "```",
        "",
        "Inside Neovim, you can also compile and run it with:",
        "",
        "```vim",
        ":RunP",
        "```",
        "",
        "When you are ready to commit your work, use:",
        "",
        "```vim",
        ":GitShip",
        "```",
      },
    },
    {
      step = "style",
      relative_path = ".clang-format",
      lines = {
        "BasedOnStyle: LLVM",
        "IndentWidth: 4",
        "TabWidth: 4",
        "UseTab: Always",
        "BreakBeforeBraces: Attach",
        "ColumnLimit: 100",
        "SortIncludes: CaseSensitive",
      },
    },
    {
      step = "style",
      relative_path = ".editorconfig",
      lines = {
        "root = true",
        "",
        "[*]",
        "charset = utf-8",
        "end_of_line = lf",
        "insert_final_newline = true",
        "trim_trailing_whitespace = true",
        "",
        "[*.{c,cc,cpp,cxx,h,hh,hpp,hxx}]",
        "indent_style = tab",
        "indent_size = 4",
        "",
        "[CMakeLists.txt]",
        "indent_style = space",
        "indent_size = 4",
        "",
        "[*.cmake]",
        "indent_style = space",
        "indent_size = 4",
      },
    },
  }
end

local function create_directory(path)
  local ok, error_message = uv.fs_mkdir(path, 493)
  if not ok then
    return nil, error_message or "could not create directory"
  end
  return true, nil
end

local function write_file(path, lines)
  if uv.fs_stat(path) then
    return nil, "refusing to overwrite " .. display_path(path)
  end

  local file, open_error = uv.fs_open(path, "w", 420)
  if not file then
    return nil, open_error or "could not open file"
  end

  local content = #lines > 0 and (table.concat(lines, "\n") .. "\n") or ""
  local offset = 0

  while offset < #content do
    local written, write_error = uv.fs_write(file, content:sub(offset + 1), offset)
    if not written then
      uv.fs_close(file)
      return nil, write_error or "could not write file"
    end
    offset = offset + written
  end

  local closed, close_error = uv.fs_close(file)
  if not closed then
    return nil, close_error or "could not close file"
  end

  return true, nil
end

local function fail_creation(step_id, message)
  if step_id then
    set_step(step_id, "error")
  end

  state.busy = false
  state.phase = "failed"
  state.error_message = tostring(message)
  render_progress()
  notify(state.error_message, vim.log.levels.ERROR)
end

local function run_process(command, cwd, callback)
  local ok, process_or_error = pcall(vim.system, command, {
    cwd = cwd,
    text = true,
  }, function(result)
    vim.schedule(function()
      callback(result)
    end)
  end)

  if not ok then
    vim.schedule(function()
      callback({
        code = -1,
        stdout = "",
        stderr = tostring(process_or_error),
      })
    end)
  end
end

local function concise_process_error(result)
  local message = result.stderr or result.stdout or ""
  message = message:gsub("\r", ""):gsub("\n+$", "")
  local first_line = message:match("([^\n]+)")
  return first_line or ("process exited with code " .. tostring(result.code))
end

local function finish_project(git_warning)
  state.busy = false
  state.phase = "done"
  state.error_message = git_warning
  state.last_project = state.target_dir
  vim.g.projectstart_last_project = state.target_dir
  render_progress()

  pcall(vim.api.nvim_exec_autocmds, "User", {
    pattern = "ProjectStartCreated",
    data = {
      name = state.project_name,
      root = state.target_dir,
      main = vim.fs.joinpath(state.target_dir, "src", "main.cpp"),
    },
  })

  if git_warning then
    notify("Project created, but Git setup needs attention.", vim.log.levels.WARN)
  else
    notify("Created " .. state.project_name .. ".")
  end
end

local function initialize_git()
  if not config.git.enabled then
    set_step("git", "skipped", "disabled")
    finish_project(nil)
    return
  end

  if vim.fn.executable("git") ~= 1 then
    set_step("git", "warning", "git not found")
    finish_project("Git is not installed or is not on PATH.")
    return
  end

  set_step("git", "running")
  render_progress()

  local branch = config.git.initial_branch
  run_process({ "git", "init", "-q", "-b", branch }, state.target_dir, function(result)
    if result.code == 0 then
      set_step("git", "success", branch)
      finish_project(nil)
      return
    end

    -- Older Git versions do not support `git init -b`.
    run_process({ "git", "init", "-q" }, state.target_dir, function(fallback)
      if fallback.code ~= 0 then
        set_step("git", "warning", "failed")
        finish_project(concise_process_error(fallback))
        return
      end

      run_process({
        "git",
        "symbolic-ref",
        "HEAD",
        "refs/heads/" .. branch,
      }, state.target_dir, function(rename)
        if rename.code == 0 then
          set_step("git", "success", branch)
          finish_project(nil)
        else
          set_step("git", "warning", "repository created")
          finish_project(
            "Git initialized, but the branch could not be renamed to " .. branch .. "."
          )
        end
      end)
    end)
  end)
end

local function create_project()
  state.busy = true
  state.phase = "creating"
  state.error_message = nil
  reset_steps()

  prepare_static_panel("creating")
  render_progress()

  set_step("root", "running")
  render_progress()
  local ok, error_message = create_directory(state.target_dir)
  if not ok then
    fail_creation("root", error_message)
    return
  end
  set_step("root", "success")

  local src_dir = vim.fs.joinpath(state.target_dir, "src")
  set_step("src", "running")
  render_progress()
  ok, error_message = create_directory(src_dir)
  if not ok then
    fail_creation("src", error_message)
    return
  end
  set_step("src", "success")

  local include_dir = vim.fs.joinpath(state.target_dir, "include")
  set_step("include", "running")
  render_progress()
  ok, error_message = create_directory(include_dir)
  if not ok then
    fail_creation("include", error_message)
    return
  end

  ok, error_message = write_file(vim.fs.joinpath(include_dir, ".gitkeep"), {})
  if not ok then
    fail_creation("include", error_message)
    return
  end
  set_step("include", "success")

  local files = generated_files(state.project_name, state.target_name)
  local completed_steps = {}

  for index, file in ipairs(files) do
    if not completed_steps[file.step] then
      set_step(file.step, "running")
      render_progress()
    end

    local path = vim.fs.joinpath(state.target_dir, file.relative_path)
    ok, error_message = write_file(path, file.lines)
    if not ok then
      fail_creation(file.step, error_message)
      return
    end

    completed_steps[file.step] = true

    local next_uses_same_step = false
    for next_index = index + 1, #files do
      if files[next_index].step == file.step then
        next_uses_same_step = true
        break
      end
    end

    if not next_uses_same_step then
      set_step(file.step, "success")
    end
  end

  initialize_git()
end

function M._accept_project_name(raw_name)
  if state.busy then
    return
  end

  state.input_value = raw_name or ""
  local project_name, error_message = validate_project_name(raw_name)
  if not project_name then
    render_prompt(error_message)
    return
  end

  state.project_name = project_name
  state.target_name = cmake_target_name(project_name)
  state.target_dir = vim.fs.normalize(vim.fs.joinpath(state.base_dir, project_name))
  state.input_value = ""
  create_project()
end

function M.start(project_name)
  if state.busy then
    notify("A project is already being created.", vim.log.levels.WARN)
    return
  end

  local source_win = find_source_window()
  if window_in_current_tab(source_win) then
    state.source_win = source_win
    state.base_dir = vim.api.nvim_win_call(source_win, function()
      return vim.fn.getcwd()
    end)
  else
    state.base_dir = vim.fn.getcwd()
  end

  state.base_dir = vim.fs.normalize(state.base_dir)

  local base_stat = uv.fs_stat(state.base_dir)
  if not base_stat or base_stat.type ~= "directory" then
    notify("The current working directory is unavailable.", vim.log.levels.ERROR)
    return
  end

  state.project_name = nil
  state.target_name = nil
  state.target_dir = nil
  state.error_message = nil
  state.input_value = ""

  render_prompt(nil)

  if project_name and vim.trim(project_name) ~= "" then
    stop_insert_mode()
    vim.schedule(function()
      M._accept_project_name(project_name)
    end)
  end
end

function M.open_last()
  local root = state.last_project or vim.g.projectstart_last_project
  if not root or not uv.fs_stat(root) then
    notify("No created project is available in this session.", vim.log.levels.WARN)
    return
  end

  local main_file = vim.fs.joinpath(root, "src", "main.cpp")
  if not uv.fs_stat(main_file) then
    notify("The project's src/main.cpp file is missing.", vim.log.levels.ERROR)
    return
  end

  local source_win = state.source_win
  if not window_in_current_tab(source_win) then
    source_win = find_source_window()
  end

  close_panel(false)

  if window_in_current_tab(source_win) then
    vim.api.nvim_set_current_win(source_win)
  end

  vim.api.nvim_set_current_dir(root)
  vim.cmd("edit " .. vim.fn.fnameescape(main_file))
  notify("Opened " .. display_path(root) .. ".")
end

function M.health()
  if state.busy then
    notify("Wait for project creation to finish.", vim.log.levels.WARN)
    return
  end

  prepare_static_panel("health")

  local version = vim.version()
  local function tool_line(command, purpose)
    if vim.fn.executable(command) == 1 then
      return "  ✓ " .. command .. "  " .. purpose
    end
    return "  ✗ " .. command .. "  not found"
  end

  set_panel_lines({
    "",
    "  PROJECTSTART",
    "  Tool check",
    "  ─────────────────────────────────────",
    "",
    "  ✓ Neovim  "
      .. version.major
      .. "."
      .. version.minor
      .. "."
      .. version.patch,
    tool_line("git", "repository setup"),
    tool_line("g++", "direct compilation and RunP"),
    tool_line("cmake", "CMake builds"),
    tool_line("clang-format", "optional formatting"),
    "",
    "  Only Git is used while generating the",
    "  project. The other tools are checked so",
    "  you know what is ready afterward.",
    "",
    "  r   Start a project",
    "  ?   Show help",
    "  q   Close",
  }, false)
end

function M.help()
  if state.busy then
    notify("Wait for project creation to finish.", vim.log.levels.WARN)
    return
  end

  prepare_static_panel("help")
  set_panel_lines({
    "",
    "  PROJECTSTART",
    "  Help",
    "  ─────────────────────────────────────",
    "",
    "  Commands",
    "",
    "  :ProjectStart",
    "    Ask for a name and create a project",
    "    inside Neovim's working directory.",
    "",
    "  :ProjectStart <name>",
    "    Create a named project immediately.",
    "",
    "  :PS",
    "    Short alias for :ProjectStart.",
    "",
    "  :ProjectStartLast",
    "    Open the last project created during",
    "    this Neovim session.",
    "",
    "  :ProjectStartHealth",
    "    Check Git, g++, CMake and formatting.",
    "",
    "  :ProjectStartClose",
    "    Close this panel.",
    "",
    "  Generated template",
    "",
    "  • C++20 source and include folders",
    "  • CMake with useful warning flags",
    "  • Git repository using branch "
      .. config.git.initial_branch,
    "  • README with build commands",
    "  • Git ignore and formatting settings",
    "",
    "  Safety",
    "",
    "  Existing project folders and files are",
    "  never overwritten.",
    "",
    "  r   Start a project",
    "  q   Close",
  }, false)
end

function M.close()
  close_panel(true)
end

local function create_command(name, callback, options)
  pcall(vim.api.nvim_del_user_command, name)
  vim.api.nvim_create_user_command(name, callback, options)
end

function M.setup(options)
  options = options or {}
  config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), options)
  define_highlights()

  create_command("ProjectStart", function(command)
    M.start(command.args)
  end, {
    nargs = "*",
    desc = "Create a new C++ project",
  })

  create_command("PS", function(command)
    M.start(command.args)
  end, {
    nargs = "*",
    desc = "Create a new C++ project",
  })

  create_command("ProjectStartLast", function()
    M.open_last()
  end, {
    desc = "Open the last project created by ProjectStart",
  })

  create_command("ProjectStartHealth", function()
    M.health()
  end, {
    desc = "Check tools used by ProjectStart projects",
  })

  create_command("ProjectStartHelp", function()
    M.help()
  end, {
    desc = "Show ProjectStart commands and generated files",
  })

  create_command("ProjectStartClose", function()
    M.close()
  end, {
    desc = "Close the ProjectStart panel",
  })
end

M.setup(vim.g.projectstart_config)

return M
