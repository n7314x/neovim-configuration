-- CopyPlus: reliable system clipboard copying for Neovim 0.11+
--
-- Recommended location:
--   ~/.config/nvim/plugin/copyplus.lua
--
-- CopyPlus keeps Neovim's normal yank language intact. Commands such as yy,
-- yw, yiw, y$, 3yy, visual yanks, block yanks, and named-register yanks still
-- behave normally. After a yank completes, CopyPlus sends the exact contents
-- to the real system clipboard.

local M = {}

local defaults = {
  -- "osc52" is recommended for ChromeOS, SSH, and terminal-only systems.
  -- "provider" uses Neovim's detected clipboard program.
  -- "auto" tries the detected provider first, then falls back to OSC 52.
  transport = "osc52",
  clipboard_register = "+",
  replace_y_key = true,

  highlight = {
    enabled = true,
    group = "IncSearch",
    timeout = 180,
  },

  feedback = {
    enabled = true,
  },

  -- History only lives in memory and disappears when Neovim closes.
  history = {
    enabled = true,
    limit = 30,
    preview_length = 72,
  },
}

local config = vim.deepcopy(defaults)

local state = {
  copy_handler = nil,
  history = {},
  last_copy = nil,
  last_error = nil,
  report_buf = nil,
  report_win = nil,
}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "CopyPlus" })
end

local function valid_buffer(buf)
  return buf ~= nil and vim.api.nvim_buf_is_valid(buf)
end

local function valid_window(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

local function close_report()
  if valid_window(state.report_win) then
    pcall(vim.api.nvim_win_close, state.report_win, true)
  end

  state.report_win = nil

  if valid_buffer(state.report_buf) then
    pcall(vim.api.nvim_buf_delete, state.report_buf, { force = true })
  end

  state.report_buf = nil
end

local function open_report(title, lines)
  close_report()

  if #vim.api.nvim_list_uis() == 0 then
    notify(table.concat(lines, "\n"))
    return
  end

  local widest = 0
  for _, line in ipairs(lines) do
    widest = math.max(widest, vim.fn.strdisplaywidth(line))
  end

  local max_width = math.max(vim.o.columns - 4, 1)
  local max_height = math.max(vim.o.lines - 4, 1)
  local width = math.min(math.max(widest + 2, 46), max_width)
  local height = math.min(math.max(#lines, 1), max_height)
  local row = math.max(math.floor((vim.o.lines - height) / 2) - 1, 0)
  local column = math.max(math.floor((vim.o.columns - width) / 2), 0)

  local buf = vim.api.nvim_create_buf(false, true)
  state.report_buf = buf

  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].buflisted = false
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    row = row,
    col = column,
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = " CopyPlus: " .. title .. " ",
    title_pos = "center",
  })
  state.report_win = win

  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false

  local key_options = { buffer = buf, silent = true, nowait = true }
  vim.keymap.set("n", "q", close_report,
    vim.tbl_extend("force", key_options, { desc = "CopyPlus: close report" }))
  vim.keymap.set("n", "<Esc>", close_report,
    vim.tbl_extend("force", key_options, { desc = "CopyPlus: close report" }))
end

local function copy_lines(lines)
  local result = {}
  for index, line in ipairs(lines or {}) do
    result[index] = tostring(line)
  end
  return result
end

local function same_contents(left, right)
  if not left or not right or left.regtype ~= right.regtype then
    return false
  end

  if #left.lines ~= #right.lines then
    return false
  end

  for index, line in ipairs(left.lines) do
    if line ~= right.lines[index] then
      return false
    end
  end

  return true
end


local function add_to_history(lines, regtype, source)
  if not config.history.enabled or config.history.limit < 1 then
    return
  end

  local entry = {
    lines = copy_lines(lines),
    regtype = regtype,
    source = source or "copy",
    time = os.time(),
  }

  if same_contents(state.history[1], entry) then
    state.history[1].time = entry.time
    state.history[1].source = entry.source
    return
  end

  table.insert(state.history, 1, entry)

  while #state.history > config.history.limit do
    table.remove(state.history)
  end
end

local function copy_summary(lines, regtype)
  local text = table.concat(lines, "\n")
  local character_count = vim.fn.strchars(text)
  local kind = regtype:sub(1, 1)

  if kind == "V" then
    return string.format(
      "%d %s",
      #lines,
      #lines == 1 and "line" or "lines"
    )
  end

  if kind == "\022" then
    return string.format(
      "%d block %s",
      #lines,
      #lines == 1 and "row" or "rows"
    )
  end

  return string.format(
    "%d %s",
    character_count,
    character_count == 1 and "character" or "characters"
  )
end

local function show_copy_feedback(lines, regtype)
  if not config.feedback.enabled then
    return
  end

  local message = "CopyPlus: copied " .. copy_summary(lines, regtype) .. " to clipboard"
  vim.schedule(function()
    pcall(vim.api.nvim_echo, { { message, "MoreMsg" } }, false, {})
  end)
end

local function get_osc52_handler()
  if state.copy_handler then
    return state.copy_handler
  end

  local ok, osc52 = pcall(require, "vim.ui.clipboard.osc52")
  if not ok or type(osc52) ~= "table" or type(osc52.copy) ~= "function" then
    return nil, "Neovim's OSC 52 clipboard module is unavailable"
  end

  local handler_ok, handler = pcall(osc52.copy, config.clipboard_register)
  if not handler_ok or type(handler) ~= "function" then
    return nil, "Neovim could not create the OSC 52 copy handler"
  end

  state.copy_handler = handler
  return state.copy_handler
end

local function copy_with_osc52(lines, regtype)
  local handler, handler_error = get_osc52_handler()
  if not handler then
    return false, handler_error
  end

  local ok, error_message = pcall(handler, lines, regtype)
  if not ok then
    return false, tostring(error_message)
  end

  return true
end

local function copy_with_provider(lines, regtype)
  local ok, result = pcall(
    vim.fn.setreg,
    config.clipboard_register,
    lines,
    regtype
  )

  if not ok then
    return false, tostring(result)
  end

  return true
end

local function write_neovim_registers(lines, regtype)
  -- The unnamed register makes plain `p` work. Register 0 keeps the copied
  -- text available even after a later delete or change operation.
  pcall(vim.fn.setreg, '"', lines, regtype)
  pcall(vim.fn.setreg, "0", lines, regtype)
end

local function copy_to_clipboard(lines, regtype, options)
  options = options or {}
  lines = copy_lines(lines)
  regtype = regtype or "v"

  if #lines == 0 then
    lines = { "" }
  end

  local ok
  local error_message

  if config.transport == "provider" then
    ok, error_message = copy_with_provider(lines, regtype)
  elseif config.transport == "auto" then
    if vim.fn.has("clipboard") == 1 then
      ok, error_message = copy_with_provider(lines, regtype)
    end

    if not ok then
      ok, error_message = copy_with_osc52(lines, regtype)
    end
  else
    ok, error_message = copy_with_osc52(lines, regtype)
  end

  if not ok then
    state.last_error = error_message or "Unknown clipboard error"
    vim.schedule(function()
      notify(
        "Clipboard copy failed: " .. state.last_error .. ". Run :CopyHealth.",
        vim.log.levels.ERROR
      )
    end)
    return false
  end

  if options.update_registers then
    write_neovim_registers(lines, regtype)
  end

  state.last_error = nil
  state.last_copy = {
    lines = copy_lines(lines),
    regtype = regtype,
    source = options.source or "copy",
    time = os.time(),
  }

  if options.add_history ~= false then
    add_to_history(lines, regtype, options.source)
  end

  if options.feedback ~= false then
    show_copy_feedback(lines, regtype)
  end

  return true
end

local function highlight_yank(event)
  if not config.highlight.enabled then
    return
  end

  local options = {
    event = event,
    higroup = config.highlight.group,
    timeout = config.highlight.timeout,
  }

  if vim.hl and type(vim.hl.hl_op) == "function" then
    pcall(vim.hl.hl_op, options)
    return
  end

  if vim.highlight and type(vim.highlight.on_yank) == "function" then
    pcall(vim.highlight.on_yank, {
      higroup = config.highlight.group,
      timeout = config.highlight.timeout,
    })
  end
end

local function on_yank()
  local event = vim.deepcopy(vim.v.event)
  if event.operator ~= "y" then
    return
  end

  highlight_yank(event)

  copy_to_clipboard(event.regcontents, event.regtype, {
    source = event.visual and "visual yank" or "yank",
    update_registers = false,
  })
end

local function current_file_name(modifier)
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" then
    notify("The current buffer does not have a file name.", vim.log.levels.ERROR)
    return nil
  end

  return vim.fn.fnamemodify(name, modifier)
end

local function copy_text(text, source)
  return copy_to_clipboard({ text }, "v", {
    source = source,
    update_registers = true,
  })
end

function M.copy_all()
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  copy_to_clipboard(lines, "V", {
    source = "entire buffer",
    update_registers = true,
  })
end

function M.copy_range(first_line, last_line)
  local lines = vim.api.nvim_buf_get_lines(0, first_line - 1, last_line, false)
  copy_to_clipboard(lines, "V", {
    source = "line range",
    update_registers = true,
  })
end

function M.copy_path()
  local path = current_file_name(":p")
  if path then
    copy_text(path, "absolute file path")
  end
end

function M.copy_relative_path()
  local path = current_file_name(":.")
  if path then
    copy_text(path, "relative file path")
  end
end

function M.copy_file_name()
  local name = current_file_name(":t")
  if name then
    copy_text(name, "file name")
  end
end

function M.copy_last()
  local entry = state.history[1] or state.last_copy
  if not entry then
    notify("Copy history is empty.", vim.log.levels.WARN)
    return
  end

  copy_to_clipboard(entry.lines, entry.regtype, {
    source = "copy history",
    update_registers = true,
    add_history = false,
  })
end

local function history_preview(entry)
  local text = table.concat(entry.lines, " ")
  text = text:gsub("\t", "  "):gsub("%s+", " ")

  if text == "" then
    text = "[empty]"
  end

  local limit = config.history.preview_length
  if vim.fn.strchars(text) > limit then
    text = vim.fn.strcharpart(text, 0, math.max(limit - 3, 1)) .. "..."
  end

  return string.format(
    "%s | %s | %s",
    os.date("%H:%M:%S", entry.time),
    copy_summary(entry.lines, entry.regtype),
    text
  )
end

function M.history()
  if #state.history == 0 then
    notify("Copy history is empty.", vim.log.levels.WARN)
    return
  end

  local choices = {}
  for index, entry in ipairs(state.history) do
    choices[index] = {
      entry = entry,
      label = string.format("%2d. %s", index, history_preview(entry)),
    }
  end

  vim.ui.select(choices, {
    prompt = "CopyPlus history, choose text to copy again:",
    kind = "copyplus_history",
    format_item = function(item)
      return item.label
    end,
  }, function(choice)
    if not choice then
      return
    end

    copy_to_clipboard(choice.entry.lines, choice.entry.regtype, {
      source = "copy history",
      update_registers = true,
      add_history = false,
    })
  end)
end

function M.clear_history()
  state.history = {}
  notify("Copy history cleared.")
end

function M.test()
  local text = "CopyPlus clipboard test at " .. os.date("%Y-%m-%d %H:%M:%S")
  if copy_text(text, "clipboard test") then
    notify("Test text copied. Paste into Chrome to confirm it worked.")
  end
end

function M.health()
  local version = vim.version()
  local osc52_ok = pcall(require, "vim.ui.clipboard.osc52")
  local ui_count = #vim.api.nvim_list_uis()
  local last_copy = state.last_copy
      and (os.date("%H:%M:%S", state.last_copy.time) .. " from " .. state.last_copy.source)
    or "none this session"

  local lines = {
    "Clipboard status",
    "",
    string.format(
      "  Neovim version:       %d.%d.%d",
      version.major,
      version.minor,
      version.patch
    ),
    "  Transport:             " .. config.transport,
    "  Clipboard register:    " .. config.clipboard_register,
    "  OSC 52 module:         " .. (osc52_ok and "available" or "missing"),
    "  Attached UIs:          " .. tostring(ui_count),
    "  TERM:                  " .. (vim.env.TERM or "not set"),
    "  Inside tmux:           " .. (vim.env.TMUX and "yes" or "no"),
    "  Last successful copy:  " .. last_copy,
    "  Last error:            " .. (state.last_error or "none"),
    "  History entries:       " .. tostring(#state.history),
    "",
    "Real clipboard test",
    "",
    "  1. Close this window with q or Esc.",
    "  2. Run :CopyTest.",
    "  3. Open Chrome and paste into a text field.",
    "",
    "OSC 52 can confirm that Neovim sent the copy command, but the terminal",
    "does not send back confirmation that it accepted the clipboard text.",
  }

  open_report("Health", lines)
end

function M.help()
  open_report("Help", {
    "Yank keys",
    "",
    "  y{motion}             Copy a motion, such as yw, yiw, y$, or yap",
    "  yy                    Copy the current line",
    "  3yy                   Copy three lines",
    "  y                     Copy a Visual or Visual Block selection",
    "  Y                     Copy using Neovim's normal Y behavior",
    "",
    "Copy commands",
    "",
    "  :CopyAll              Copy the entire current buffer",
    "  :CopyRange            Copy the current line",
    "  :'<,'>CopyRange       Copy visually selected lines",
    "  :CopyPath             Copy the absolute file path",
    "  :CopyRelativePath     Copy the path relative to Neovim's directory",
    "  :CopyFileName         Copy only the current file name",
    "  :CopyLast             Copy the latest history entry again",
    "  :CopyHistory          Choose an earlier copy",
    "  :CopyClearHistory     Clear the in-memory history",
    "  :CopyTest             Copy test text for a Chrome paste test",
    "  :CopyHealth           Show clipboard diagnostics",
    "  :CopyHelp             Show this guide",
    "  :CopyClose            Close a CopyPlus report",
    "",
    "Paste behavior",
    "",
    "  p or P                Paste the latest yank inside Neovim",
    "  ChromeOS paste        Use the normal ChromeOS paste shortcut outside",
    "                        Neovim after copying with y",
    "",
    "Copy history stays in memory and is erased when Neovim closes.",
    "Press q or Esc to close this window.",
  })
end

function M.close()
  close_report()
end

local function create_command(name, callback, options)
  options = options or {}
  options.force = true
  vim.api.nvim_create_user_command(name, callback, options)
end

local function install_yank_keymaps()
  if not config.replace_y_key then
    return
  end

  -- The <Plug> layer makes CopyPlus own the y mappings while the nonrecursive
  -- right-hand side still invokes Neovim's mature built-in yank operator.
  vim.keymap.set("n", "<Plug>(CopyPlusYank)", "y", { silent = true })
  vim.keymap.set("x", "<Plug>(CopyPlusYank)", "ygv", { silent = true })
  vim.keymap.set("n", "<Plug>(CopyPlusYankLine)", "Y", { silent = true })
  vim.keymap.set("x", "<Plug>(CopyPlusYankLine)", "Ygv", { silent = true })

  vim.keymap.set("n", "y", "<Plug>(CopyPlusYank)", {
    remap = true,
    silent = true,
    desc = "CopyPlus: yank to Neovim and the system clipboard",
  })
  vim.keymap.set("x", "y", "<Plug>(CopyPlusYank)", {
    remap = true,
    silent = true,
    desc = "CopyPlus: copy selection to Neovim and the system clipboard",
  })
  vim.keymap.set("n", "Y", "<Plug>(CopyPlusYankLine)", {
    remap = true,
    silent = true,
    desc = "CopyPlus: line yank to Neovim and the system clipboard",
  })
  vim.keymap.set("x", "Y", "<Plug>(CopyPlusYankLine)", {
    remap = true,
    silent = true,
    desc = "CopyPlus: linewise selection to Neovim and the system clipboard",
  })
end

local function validate_config()
  local transports = {
    auto = true,
    osc52 = true,
    provider = true,
  }

  if not transports[config.transport] then
    notify(
      "Invalid transport '" .. tostring(config.transport) .. "'. Using osc52.",
      vim.log.levels.WARN
    )
    config.transport = "osc52"
  end

  if config.clipboard_register ~= "+" and config.clipboard_register ~= "*" then
    notify("clipboard_register must be '+' or '*'. Using '+'.", vim.log.levels.WARN)
    config.clipboard_register = "+"
  end

  config.history.limit = math.max(math.floor(tonumber(config.history.limit) or 30), 0)
  config.history.preview_length = math.max(
    math.floor(tonumber(config.history.preview_length) or 72),
    12
  )
end

function M.setup(options)
  config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), options or {})
  validate_config()
  state.copy_handler = nil

  local group = vim.api.nvim_create_augroup("CopyPlus", { clear = true })
  vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    pattern = "*",
    callback = on_yank,
    desc = "Copy every yank to the system clipboard",
  })

  install_yank_keymaps()

  create_command("CopyAll", M.copy_all, {
    desc = "Copy the entire current buffer",
  })
  create_command("CopyRange", function(command_options)
    M.copy_range(command_options.line1, command_options.line2)
  end, {
    range = true,
    desc = "Copy a line range",
  })
  create_command("CopyPath", M.copy_path, {
    desc = "Copy the absolute path of the current file",
  })
  create_command("CopyRelativePath", M.copy_relative_path, {
    desc = "Copy the current file path relative to Neovim's directory",
  })
  create_command("CopyFileName", M.copy_file_name, {
    desc = "Copy the current file name",
  })
  create_command("CopyLast", M.copy_last, {
    desc = "Copy the latest CopyPlus history entry again",
  })
  create_command("CopyHistory", M.history, {
    desc = "Choose an earlier CopyPlus entry to copy again",
  })
  create_command("CopyClearHistory", M.clear_history, {
    desc = "Clear CopyPlus's in-memory history",
  })
  create_command("CopyTest", M.test, {
    desc = "Copy test text to the system clipboard",
  })
  create_command("CopyHealth", M.health, {
    desc = "Show CopyPlus clipboard diagnostics",
  })
  create_command("CopyHelp", M.help, {
    desc = "Show CopyPlus commands and usage",
  })
  create_command("CopyClose", M.close, {
    desc = "Close a CopyPlus report window",
  })
end

-- Edit the defaults near the top for permanent customization, or define
-- vim.g.copyplus_config before this file loads.
M.setup(vim.g.copyplus_config or {})

return M
