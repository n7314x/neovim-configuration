-- GitPilot: a dependency-free Git workflow plugin for Neovim 0.11+
--
-- Recommended location:
--   ~/.config/nvim/plugin/gitpilot.lua
--
-- Main workflow:
--   :GitShip or :GS
--   1. Saves modified files inside the repository.
--   2. Runs `git add .` from the repository root.
--   3. Prompts for a commit message.
--   4. Creates the commit.
--   5. Asks whether to push with Y or N.

local M = {}
local uv = vim.uv

local defaults = {
  save_before_action = true,
  log_count = 30,
  max_log_count = 200,

  output = {
    width = 0.42,
    minimum_width = 44,
  },

  prompts = {
    commit = "Commit message: ",
    push = "Push this commit now? [y/N]: ",
    unstage = "Unstage every staged file? [y/N]: ",
  },

  -- These mappings only exist inside the GitPilot output window.
  output_keys = {
    close = "q",
    refresh = "r",
    ship = "s",
    push = "p",
    help = "?",
  },
}

local config = vim.deepcopy(defaults)

local state = {
  busy = false,
  operation = nil,
  root = nil,
  source_win = nil,
  output_win = nil,
  output_buf = nil,
  refresh = nil,
}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "GitPilot" })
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

local function normalized_lines(text)
  if not text or text == "" then
    return {}
  end

  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local lines = vim.split(text, "\n", { plain = true })

  while #lines > 0 and lines[#lines] == "" do
    table.remove(lines)
  end

  return lines
end

local function set_buffer_lines(buf, lines)
  if not valid_buffer(buf) then
    return
  end

  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
end

local function append_buffer_lines(buf, lines)
  if not valid_buffer(buf) or #lines == 0 then
    return
  end

  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, -1, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
end

local function close_output_window()
  if valid_window(state.output_win) then
    pcall(vim.api.nvim_win_close, state.output_win, true)
  end
  state.output_win = nil

  if window_in_current_tab(state.source_win) then
    pcall(vim.api.nvim_set_current_win, state.source_win)
  end
end

local function set_output_keymaps(buf)
  local options = { buffer = buf, silent = true, nowait = true }

  vim.keymap.set("n", config.output_keys.close, close_output_window,
    vim.tbl_extend("force", options, { desc = "GitPilot: close output" }))

  vim.keymap.set("n", config.output_keys.refresh, function()
    if state.refresh then
      state.refresh()
    else
      notify("Nothing is available to refresh.", vim.log.levels.WARN)
    end
  end, vim.tbl_extend("force", options, { desc = "GitPilot: refresh output" }))

  vim.keymap.set("n", config.output_keys.ship, function()
    M.ship()
  end, vim.tbl_extend("force", options, { desc = "GitPilot: ship changes" }))

  vim.keymap.set("n", config.output_keys.push, function()
    M.push()
  end, vim.tbl_extend("force", options, { desc = "GitPilot: push" }))

  vim.keymap.set("n", config.output_keys.help, function()
    M.help()
  end, vim.tbl_extend("force", options, { desc = "GitPilot: show help" }))
end

local function ensure_output_buffer()
  if valid_buffer(state.output_buf) then
    return state.output_buf
  end

  local buf = vim.api.nvim_create_buf(false, true)
  state.output_buf = buf

  pcall(vim.api.nvim_buf_set_name, buf, "GitPilot://output")
  vim.bo[buf].buflisted = false
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false

  set_output_keymaps(buf)
  return buf
end

local function ensure_output_window(focus)
  local buf = ensure_output_buffer()

  if window_in_current_tab(state.output_win) then
    vim.api.nvim_win_set_buf(state.output_win, buf)
    if focus then
      vim.api.nvim_set_current_win(state.output_win)
    end
    return state.output_win
  end

  local original_win = vim.api.nvim_get_current_win()
  if original_win ~= state.output_win then
    state.source_win = original_win
  end

  vim.cmd("botright vsplit")
  vim.cmd("wincmd L")

  local output_win = vim.api.nvim_get_current_win()
  state.output_win = output_win
  vim.api.nvim_win_set_buf(output_win, buf)

  local available_width = math.max(vim.o.columns - 24, 20)
  local requested_width = math.max(
    config.output.minimum_width,
    math.floor(vim.o.columns * config.output.width)
  )

  pcall(vim.api.nvim_win_set_width, output_win, math.min(requested_width, available_width))
  vim.wo[output_win].number = false
  vim.wo[output_win].relativenumber = false
  vim.wo[output_win].signcolumn = "no"
  vim.wo[output_win].wrap = false

  if not focus and valid_window(original_win) then
    vim.api.nvim_set_current_win(original_win)
  end

  return output_win
end

local function output_header(title, root)
  return {
    "GitPilot | " .. title,
    "Repository: " .. (root or "Not detected"),
    "Started: " .. os.date("%Y-%m-%d %H:%M:%S"),
    string.rep("-", 72),
    "",
  }
end

local function reset_output(title, root, focus, filetype)
  ensure_output_window(focus == true)
  local buf = ensure_output_buffer()
  vim.bo[buf].filetype = filetype or "git"
  set_buffer_lines(buf, output_header(title, root))
end

local function append_lines(lines)
  ensure_output_window(false)
  append_buffer_lines(ensure_output_buffer(), lines)
end

local function append_text(text)
  append_lines(normalized_lines(text))
end

local function append_event(kind, message)
  append_lines({ string.format("[%s] [%-5s] %s", os.date("%H:%M:%S"), kind, message) })
end

local function show_view(title, root, text, filetype, empty_message)
  reset_output(title, root, true, filetype)
  local lines = normalized_lines(text)

  if #lines == 0 then
    lines = { empty_message or "No output." }
  end

  append_lines(lines)
  pcall(vim.api.nvim_win_set_cursor, state.output_win, { 1, 0 })
end

local function display_argument(argument)
  argument = tostring(argument)
  if argument:find("[%s\"']") then
    return string.format("%q", argument)
  end
  return argument
end

local function display_git_command(arguments)
  local parts = { "git" }
  for _, argument in ipairs(arguments) do
    table.insert(parts, display_argument(argument))
  end
  return table.concat(parts, " ")
end

local function append_process_output(result)
  if result.stdout and result.stdout ~= "" then
    append_text(result.stdout)
  end
  if result.stderr and result.stderr ~= "" then
    append_text(result.stderr)
  end
end

local function begin_operation(name)
  if state.busy then
    notify(
      "Wait for " .. (state.operation or "the current Git operation") .. " to finish.",
      vim.log.levels.WARN
    )
    return false
  end

  state.busy = true
  state.operation = name
  return true
end

local function finish_operation()
  state.busy = false
  state.operation = nil
end

local function starting_directory()
  local current_buf = vim.api.nvim_get_current_buf()

  if current_buf == state.output_buf and state.root then
    return state.root
  end

  local name = vim.api.nvim_buf_get_name(current_buf)
  if name == "" then
    return vim.fn.getcwd()
  end

  local stat = uv.fs_stat(name)
  if stat and stat.type == "directory" then
    return vim.fs.normalize(name)
  end

  return vim.fs.normalize(vim.fs.dirname(name) or vim.fn.getcwd())
end

local function detect_repository(callback)
  local start = starting_directory()

  vim.system(
    { "git", "-C", start, "rev-parse", "--show-toplevel" },
    { text = true },
    function(result)
      vim.schedule(function()
        if result.code ~= 0 then
          local message = vim.trim(result.stderr or "")
          if message == "" then
            message = "The current file is not inside a Git repository."
          end
          callback(nil, message)
          return
        end

        local root = vim.trim(result.stdout or "")
        if root == "" then
          callback(nil, "Git returned an empty repository path.")
          return
        end

        root = vim.fs.normalize(root)
        state.root = root
        callback(root, nil)
      end)
    end
  )
end

local function with_repository(operation_name, callback)
  if not begin_operation(operation_name) then
    return
  end

  if vim.fn.executable("git") ~= 1 then
    finish_operation()
    notify("Git was not found in PATH.", vim.log.levels.ERROR)
    return
  end

  detect_repository(function(root, error_message)
    if not root then
      finish_operation()
      notify(error_message, vim.log.levels.ERROR)
      return
    end

    callback(root)
  end)
end

local function run_git(root, arguments, options, callback)
  options = options or {}

  if options.log_command ~= false then
    append_event("RUN", display_git_command(arguments))
  end

  local command = { "git" }
  vim.list_extend(command, arguments)

  local system_options = {
    cwd = root,
    text = true,
  }

  if options.env then
    system_options.env = options.env
  end

  vim.system(command, system_options, function(result)
    vim.schedule(function()
      if options.log_output then
        append_process_output(result)
      end
      callback(result)
    end)
  end)
end

local function fail_operation(message, result)
  if result then
    append_process_output(result)
  end
  append_event("FAIL", message)
  notify(message, vim.log.levels.ERROR)
  finish_operation()
end

local function save_repository_buffers(root)
  if not config.save_before_action then
    return true
  end

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf)
      and vim.bo[buf].buftype == ""
      and vim.bo[buf].modified
    then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= "" and vim.fs.relpath(root, vim.fs.normalize(name)) ~= nil then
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

local function prompt_commit_message(callback)
  vim.ui.input({ prompt = config.prompts.commit }, function(input)
    if input == nil then
      callback(nil, "Commit canceled. Changes remain staged.")
      return
    end

    local message = vim.trim(input)
    if message == "" then
      callback(nil, "The commit message cannot be empty. Changes remain staged.")
      return
    end

    callback(message, nil)
  end)
end

local function prompt_yes_no(prompt, callback)
  local function ask()
    vim.ui.input({ prompt = prompt }, function(input)
      if input == nil then
        callback(false)
        return
      end

      local answer = vim.trim(input):lower()
      if answer == "y" or answer == "yes" then
        callback(true)
      elseif answer == "" or answer == "n" or answer == "no" then
        callback(false)
      else
        notify("Type Y or N.", vim.log.levels.WARN)
        ask()
      end
    end)
  end

  ask()
end

local function stage_all(root, callback)
  run_git(root, { "add", "." }, { log_output = true }, function(add_result)
    if add_result.code ~= 0 then
      callback(false, nil, add_result)
      return
    end

    append_event("OK", "Changes staged.")

    run_git(
      root,
      { "diff", "--cached", "--name-status", "--color=never" },
      { log_command = false },
      function(diff_result)
        if diff_result.code ~= 0 then
          callback(false, nil, diff_result)
          return
        end

        callback(true, vim.trim(diff_result.stdout or ""), nil)
      end
    )
  end)
end

local function create_commit(root, message, callback)
  run_git(root, { "commit", "-m", message }, { log_output = true }, function(result)
    if result.code ~= 0 then
      callback(false, result)
      return
    end

    append_event("OK", "Commit created.")
    notify("Commit created successfully.")
    callback(true, result)
  end)
end

local function choose_remote(root, callback)
  run_git(root, { "remote" }, { log_command = false }, function(result)
    if result.code ~= 0 then
      callback(nil, result)
      return
    end

    local remotes = normalized_lines(result.stdout)
    if #remotes == 0 then
      callback(nil, {
        code = 1,
        stdout = "",
        stderr = "No Git remote is configured for this repository.\n",
      })
      return
    end

    for _, remote in ipairs(remotes) do
      if remote == "origin" then
        callback("origin", nil)
        return
      end
    end

    if #remotes == 1 then
      callback(remotes[1], nil)
      return
    end

    vim.ui.select(remotes, { prompt = "Select the remote to push:" }, function(choice)
      if not choice then
        callback(nil, {
          code = 1,
          stdout = "",
          stderr = "Remote selection canceled.\n",
        })
        return
      end
      callback(choice, nil)
    end)
  end)
end

local function perform_push(root, callback)
  local push_env = { GIT_TERMINAL_PROMPT = "0" }

  local function execute_push(arguments)
    run_git(root, arguments, { env = push_env }, function(result)
      append_process_output(result)

      if result.code ~= 0 then
        callback(false, result)
        return
      end

      append_event("OK", "Push completed.")
      notify("Push completed successfully.")
      callback(true, result)
    end)
  end

  run_git(
    root,
    { "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}" },
    { log_command = false },
    function(upstream_result)
      if upstream_result.code == 0 and vim.trim(upstream_result.stdout or "") ~= "" then
        execute_push({ "push" })
        return
      end

      run_git(root, { "branch", "--show-current" }, { log_command = false }, function(branch_result)
        local branch = vim.trim(branch_result.stdout or "")
        if branch_result.code ~= 0 or branch == "" then
          local result = {
            code = 1,
            stdout = branch_result.stdout or "",
            stderr = "Cannot push while HEAD is detached or the branch is unknown.\n",
          }
          append_process_output(result)
          callback(false, result)
          return
        end

        choose_remote(root, function(remote, remote_error)
          if not remote then
            append_process_output(remote_error)
            callback(false, remote_error)
            return
          end

          append_event("INFO", "No upstream found. Setting " .. remote .. "/" .. branch .. ".")
          execute_push({ "push", "--set-upstream", remote, branch })
        end)
      end)
    end
  )
end

local function offer_push(root, callback)
  prompt_yes_no(config.prompts.push, function(should_push)
    if not should_push then
      append_event("SKIP", "Push skipped.")
      callback(true)
      return
    end

    perform_push(root, function(success, result)
      if not success then
        append_event("FAIL", "Push failed. The commit still exists locally.")
        notify("Push failed. The commit still exists locally.", vim.log.levels.ERROR)
      end
      callback(success)
    end)
  end)
end

local function show_staged_changes(staged)
  append_lines({ "", "Staged changes:" })
  append_text(staged)
  append_lines({ "" })
end

function M.ship()
  with_repository("GitShip", function(root)
    if not save_repository_buffers(root) then
      finish_operation()
      return
    end

    reset_output("GitShip", root, false, "git")
    state.refresh = M.status
    append_event("INFO", "Checking the working tree.")

    run_git(root, { "status", "--porcelain=v1" }, { log_command = false }, function(status_result)
      if status_result.code ~= 0 then
        fail_operation("Could not read repository status.", status_result)
        return
      end

      if vim.trim(status_result.stdout or "") == "" then
        append_event("OK", "Working tree is clean. Nothing to commit.")
        notify("Nothing to commit.")
        finish_operation()
        return
      end

      stage_all(root, function(staged_ok, staged, stage_error)
        if not staged_ok then
          fail_operation("Could not stage the repository.", stage_error)
          return
        end

        if not staged or staged == "" then
          append_event("OK", "No committable changes remain after staging.")
          notify("No committable changes were found.")
          finish_operation()
          return
        end

        show_staged_changes(staged)

        prompt_commit_message(function(message, prompt_error)
          if not message then
            append_event("STOP", prompt_error)
            notify(prompt_error, vim.log.levels.WARN)
            finish_operation()
            return
          end

          create_commit(root, message, function(commit_ok, commit_result)
            if not commit_ok then
              fail_operation("Commit failed. Changes remain staged.", commit_result)
              return
            end

            offer_push(root, function()
              finish_operation()
            end)
          end)
        end)
      end)
    end)
  end)
end

function M.add()
  with_repository("GitAdd", function(root)
    if not save_repository_buffers(root) then
      finish_operation()
      return
    end

    reset_output("GitAdd", root, false, "git")
    state.refresh = M.status

    stage_all(root, function(success, staged, result)
      if not success then
        fail_operation("Could not stage the repository.", result)
        return
      end

      if staged and staged ~= "" then
        show_staged_changes(staged)
        notify("Changes staged successfully.")
      else
        append_event("OK", "Nothing needed to be staged.")
        notify("Nothing needed to be staged.")
      end

      finish_operation()
    end)
  end)
end

function M.commit()
  with_repository("GitCommit", function(root)
    reset_output("GitCommit", root, false, "git")
    state.refresh = M.status

    run_git(
      root,
      { "diff", "--cached", "--name-status", "--color=never" },
      { log_command = false },
      function(result)
        if result.code ~= 0 then
          fail_operation("Could not inspect staged changes.", result)
          return
        end

        local staged = vim.trim(result.stdout or "")
        if staged == "" then
          append_event("STOP", "No staged changes are available to commit.")
          notify("No staged changes are available to commit.", vim.log.levels.WARN)
          finish_operation()
          return
        end

        show_staged_changes(staged)
        prompt_commit_message(function(message, prompt_error)
          if not message then
            append_event("STOP", prompt_error)
            notify(prompt_error, vim.log.levels.WARN)
            finish_operation()
            return
          end

          create_commit(root, message, function(success, commit_result)
            if not success then
              fail_operation("Commit failed. Changes remain staged.", commit_result)
              return
            end

            offer_push(root, function()
              finish_operation()
            end)
          end)
        end)
      end
    )
  end)
end

function M.push()
  with_repository("GitPush", function(root)
    reset_output("GitPush", root, false, "git")
    state.refresh = M.status

    perform_push(root, function(success, result)
      if not success then
        fail_operation("Push failed.", nil)
        return
      end
      finish_operation()
    end)
  end)
end

function M.pull()
  with_repository("GitPull", function(root)
    if not save_repository_buffers(root) then
      finish_operation()
      return
    end

    reset_output("GitPull", root, false, "git")
    state.refresh = M.status

    run_git(
      root,
      { "pull", "--ff-only" },
      { env = { GIT_TERMINAL_PROMPT = "0" }, log_output = true },
      function(result)
        if result.code ~= 0 then
          fail_operation("Pull failed. No merge commit was created.", result)
          return
        end

        append_event("OK", "Pull completed.")
        notify("Pull completed successfully.")
        pcall(vim.cmd, "checktime")
        finish_operation()
      end
    )
  end)
end

function M.unstage()
  with_repository("GitUnstage", function(root)
    reset_output("GitUnstage", root, false, "git")
    state.refresh = M.status

    prompt_yes_no(config.prompts.unstage, function(confirmed)
      if not confirmed then
        append_event("SKIP", "Unstage canceled.")
        finish_operation()
        return
      end

      run_git(root, { "rev-parse", "--verify", "HEAD" }, { log_command = false }, function(head_result)
        local arguments = head_result.code == 0
            and { "restore", "--staged", "." }
          or { "rm", "-r", "--cached", "--ignore-unmatch", "." }

        run_git(root, arguments, { log_output = true }, function(result)
          if result.code ~= 0 then
            fail_operation("Could not unstage the repository.", result)
            return
          end

          append_event("OK", "All staged changes were unstaged. Working files were preserved.")
          notify("Staged changes were removed from the index.")
          finish_operation()
        end)
      end)
    end)
  end)
end

function M.status()
  with_repository("GitStatus", function(root)
    run_git(
      root,
      { "status", "--short", "--branch" },
      { log_command = false },
      function(result)
        if result.code ~= 0 then
          finish_operation()
          notify("Could not read Git status: " .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
          return
        end

        state.refresh = M.status
        show_view("GitStatus", root, result.stdout, "git", "Working tree clean.")
        finish_operation()
      end
    )
  end)
end

function M.diff(staged)
  with_repository(staged and "GitDiff staged" or "GitDiff", function(root)
    local arguments = { "diff" }
    if staged then
      table.insert(arguments, "--cached")
    end
    vim.list_extend(arguments, { "--no-ext-diff", "--color=never" })

    run_git(root, arguments, { log_command = false }, function(result)
      if result.code ~= 0 then
        finish_operation()
        notify("Could not create the diff: " .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
        return
      end

      state.refresh = function()
        M.diff(staged)
      end
      show_view(
        staged and "GitDiff staged" or "GitDiff",
        root,
        result.stdout,
        "diff",
        staged and "No staged changes." or "No unstaged changes."
      )
      finish_operation()
    end)
  end)
end

function M.log(count)
  count = tonumber(count) or config.log_count
  if count < 1 or count > config.max_log_count or count % 1 ~= 0 then
    notify(
      string.format("Log count must be a whole number from 1 to %d.", config.max_log_count),
      vim.log.levels.ERROR
    )
    return
  end

  with_repository("GitLog", function(root)
    run_git(
      root,
      {
        "log",
        "--graph",
        "--decorate",
        "--oneline",
        "--all",
        "--color=never",
        "--max-count=" .. tostring(count),
      },
      { log_command = false },
      function(result)
        if result.code ~= 0 then
          local error_text = vim.trim(result.stderr or "")
          local lower_error = error_text:lower()
          if lower_error:find("does not have any commits", 1, true)
            or lower_error:find("bad default revision", 1, true)
          then
            state.refresh = function()
              M.log(count)
            end
            show_view("GitLog", root, "", "git", "No commits exist yet.")
            finish_operation()
            return
          end

          finish_operation()
          notify("Could not read Git history: " .. error_text, vim.log.levels.ERROR)
          return
        end

        state.refresh = function()
          M.log(count)
        end
        show_view("GitLog", root, result.stdout, "git", "No commits exist yet.")
        finish_operation()
      end
    )
  end)
end

function M.branches()
  with_repository("GitBranches", function(root)
    run_git(
      root,
      { "branch", "--all", "--verbose", "--no-abbrev", "--color=never" },
      { log_command = false },
      function(result)
        if result.code ~= 0 then
          finish_operation()
          notify("Could not read branches: " .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
          return
        end

        state.refresh = M.branches
        show_view("GitBranches", root, result.stdout, "git", "No branches exist yet.")
        finish_operation()
      end
    )
  end)
end

function M.help()
  if state.busy then
    notify("Wait for the current Git operation to finish.", vim.log.levels.WARN)
    return
  end

  state.refresh = M.help
  show_view("Help", state.root, table.concat({
    "Main workflow",
    "  :GitShip or :GS       Stage everything, commit, then optionally push",
    "",
    "Write commands",
    "  :GitAdd               Run git add . from the repository root",
    "  :GitCommit            Commit changes that are already staged",
    "  :GitPush              Push and create an upstream when needed",
    "  :GitPull              Pull using --ff-only",
    "  :GitUnstage           Unstage everything without deleting working files",
    "",
    "Inspection commands",
    "  :GitStatus            Show branch and file status",
    "  :GitDiff              Show unstaged changes",
    "  :GitDiff!             Show staged changes",
    "  :GitLog [count]       Show commit history, default 30",
    "  :GitBranches          Show local and remote branches",
    "",
    "Output window keys",
    "  q                     Close the output window",
    "  r                     Refresh the current view",
    "  s                     Start GitShip",
    "  p                     Push",
    "  ?                     Show this help",
    "",
    "Safety behavior",
    "  Commands run asynchronously and never through a shell.",
    "  GitPull only accepts fast-forward updates.",
    "  GitUnstage preserves the working files.",
    "  A failed push does not remove the local commit.",
  }, "\n"), "git", "No help available.")
end

function M.close()
  close_output_window()
end

local function create_command(name, callback, options)
  options = options or {}
  options.force = true
  vim.api.nvim_create_user_command(name, callback, options)
end

function M.setup(options)
  config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), options or {})

  create_command("GitShip", M.ship, { desc = "Stage, commit, and optionally push" })
  create_command("GS", M.ship, { desc = "Stage, commit, and optionally push" })
  create_command("GitAdd", M.add, { desc = "Stage all repository changes" })
  create_command("GitCommit", M.commit, { desc = "Commit currently staged changes" })
  create_command("GitPush", M.push, { desc = "Push the current branch" })
  create_command("GitPull", M.pull, { desc = "Fast-forward pull the current branch" })
  create_command("GitUnstage", M.unstage, { desc = "Unstage all changes" })
  create_command("GitStatus", M.status, { desc = "Show repository status" })
  create_command("GitDiff", function(command_options)
    M.diff(command_options.bang)
  end, { bang = true, desc = "Show unstaged changes, or staged changes with !" })
  create_command("GitLog", function(command_options)
    M.log(command_options.args)
  end, { nargs = "?", desc = "Show recent commit history" })
  create_command("GitBranches", M.branches, { desc = "Show local and remote branches" })
  create_command("GitPilotHelp", M.help, { desc = "Show GitPilot commands and keys" })
  create_command("GitPilotClose", M.close, { desc = "Close the GitPilot output window" })
end

-- Edit the defaults near the top for permanent customization, or define
-- vim.g.gitpilot_config before this file loads.
M.setup(vim.g.gitpilot_config or {})

return M
