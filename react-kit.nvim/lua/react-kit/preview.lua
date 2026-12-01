local M = {}

local uv = vim.uv
local servers = {}
local config = { open_browser = true }

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "React preview" })
end

local function project_root()
    local buffer = vim.api.nvim_get_current_buf()
    local root = vim.b[buffer].react_preview_root
    if root then
        return root
    end

    local name = vim.api.nvim_buf_get_name(buffer)
    local directory = name ~= "" and vim.fs.dirname(name) or uv.cwd()
    while directory do
        local package_file = directory .. "/package.json"
        if vim.fn.filereadable(package_file) == 1 then
            local ok, package = pcall(vim.json.decode, table.concat(vim.fn.readfile(package_file), "\n"))
            if ok and type(package.scripts) == "table" and type(package.scripts.dev) == "string" then
                return directory, package.scripts.dev
            end
        end
        local parent = vim.fs.dirname(directory)
        if not parent or parent == directory then
            break
        end
        directory = parent
    end
end

local function live(job)
    return job and vim.fn.jobwait({ job }, 0)[1] == -1
end

local function add_log(server, lines)
    for _, line in ipairs(lines or {}) do
        if line ~= "" then
            server.lines[#server.lines + 1] = line
        end
    end
    while #server.lines > 300 do
        table.remove(server.lines, 1)
    end
    if server.buffer and vim.api.nvim_buf_is_valid(server.buffer) then
        vim.bo[server.buffer].modifiable = true
        vim.api.nvim_buf_set_lines(server.buffer, 0, -1, false, server.lines)
        vim.bo[server.buffer].modifiable = false
    end
end

local function free_port()
    local socket = assert(uv.new_tcp())
    assert(socket:bind("127.0.0.1", 0))
    local port = socket:getsockname().port
    socket:close()
    return port
end

local function open_browser(server)
    if server.browser_opened or not config.open_browser then
        return
    end
    server.browser_opened = true

    local command
    if vim.env.KITTY_WINDOW_ID and vim.fn.executable("terminal-browser") == 1 then
        command = { "terminal-browser", "open", "--split", "right", server.url }
    elseif vim.fn.executable("garcon-url-handler") == 1 then
        command = { "garcon-url-handler", server.url }
        notify("Open Neovim in Kitty to show the preview beside your code")
    elseif vim.fn.executable("xdg-open") == 1 then
        command = { "xdg-open", server.url }
        notify("Open Neovim in Kitty to show the preview beside your code")
    else
        notify("Preview ready: " .. server.url, vim.log.levels.WARN)
        return
    end

    vim.fn.jobstart(command, {
        detach = true,
        on_exit = function(_, code)
            vim.schedule(function()
                if code ~= 0 then
                    notify("Could not open the browser pane. Preview URL: " .. server.url,
                        vim.log.levels.ERROR)
                elseif vim.env.KITTY_WINDOW_ID and vim.env.KITTY_LISTEN_ON then
                    vim.fn.jobstart({ "kitty", "@", "--to", vim.env.KITTY_LISTEN_ON,
                        "focus-window", "--match", "id:" .. vim.env.KITTY_WINDOW_ID })
                end
            end)
        end,
    })
end

local function wait_until_ready(server)
    local timer = assert(uv.new_timer())
    server.timer = timer
    local started = uv.now()
    timer:start(100, 250, function()
        vim.schedule(function()
            if server.timer ~= timer then
                return
            end
            if not live(server.job) or uv.now() - started > 30000 then
                timer:stop()
                timer:close()
                server.timer = nil
                return
            end
            local socket = uv.new_tcp()
            socket:connect("127.0.0.1", server.port, function(error)
                socket:close()
                if not error then
                    vim.schedule(function()
                        if server.timer == timer and live(server.job) then
                            timer:stop()
                            timer:close()
                            server.timer = nil
                            notify("Preview ready: " .. server.url)
                            open_browser(server)
                        end
                    end)
                end
            end)
        end)
    end)
end

local function start_server(server, script)
    local command
    if script:match("^vite%s*$") then
        command = { server.root .. "/node_modules/.bin/vite", "--host", "127.0.0.1",
            "--port", tostring(server.port), "--strictPort" }
    elseif script:match("^vite%s") then
        command = { "npm", "run", "dev", "--", "--host", "127.0.0.1",
            "--port", tostring(server.port), "--strictPort" }
    elseif script:match("^next dev%s*$") then
        command = { "npm", "run", "dev", "--", "--hostname", "127.0.0.1",
            "--port", tostring(server.port) }
    else
        command = { "npm", "run", "dev" }
    end

    add_log(server, { "$ " .. table.concat(command, " ") })
    server.job = vim.fn.jobstart(command, {
        cwd = server.root,
        env = { PORT = tostring(server.port), HOST = "127.0.0.1" },
        on_stdout = function(_, lines)
            vim.schedule(function() add_log(server, lines) end)
        end,
        on_stderr = function(_, lines)
            vim.schedule(function() add_log(server, lines) end)
        end,
        on_exit = function(_, code)
            vim.schedule(function()
                if server.timer then
                    server.timer:stop()
                    server.timer:close()
                    server.timer = nil
                end
                if not server.stopping and code ~= 0 then
                    notify("Dev server exited with code " .. code .. "; see :ReactPreviewLogs",
                        vim.log.levels.ERROR)
                end
            end)
        end,
    })
    if server.job <= 0 then
        notify("Could not start the dev server; see :ReactPreviewLogs", vim.log.levels.ERROR)
        return
    end
    wait_until_ready(server)
end

function M.open()
    local root, script = project_root()
    if not script then
        notify("Open a file in a project whose package.json has a dev script", vim.log.levels.ERROR)
        return
    end
    if vim.fn.executable("npm") ~= 1 then
        notify("npm is missing from PATH", vim.log.levels.ERROR)
        return
    end

    local existing = servers[root]
    if existing and live(existing.job) then
        existing.browser_opened = false
        open_browser(existing)
        return
    end
    if existing and existing.installing and live(existing.installing) then
        notify("Installing project dependencies; preview will open when ready")
        return
    end

    local server = {
        root = root,
        port = free_port(),
        lines = {},
    }
    server.url = "http://127.0.0.1:" .. server.port .. "/"
    servers[root] = server

    if vim.fn.isdirectory(root .. "/node_modules") == 0 then
        local install = vim.fn.filereadable(root .. "/package-lock.json") == 1 and "ci" or "install"
        local command = { "npm", install, "--no-audit", "--no-fund" }
        add_log(server, { "$ " .. table.concat(command, " ") })
        notify("Installing dependencies for " .. vim.fs.basename(root))
        server.installing = vim.fn.jobstart(command, {
            cwd = root,
            on_stdout = function(_, lines)
                vim.schedule(function() add_log(server, lines) end)
            end,
            on_stderr = function(_, lines)
                vim.schedule(function() add_log(server, lines) end)
            end,
            on_exit = function(_, code)
                vim.schedule(function()
                    server.installing = nil
                    if server.stopping then
                        return
                    end
                    if code == 0 then
                        start_server(server, script)
                    else
                        notify("Dependency install failed; see :ReactPreviewLogs", vim.log.levels.ERROR)
                    end
                end)
            end,
        })
        if server.installing <= 0 then
            notify("Could not start npm install", vim.log.levels.ERROR)
        end
        return
    end

    start_server(server, script)
end

function M.logs()
    local root = project_root()
    local server = root and servers[root]
    if not server then
        notify("No preview has been started for this project", vim.log.levels.WARN)
        return
    end
    if not server.buffer or not vim.api.nvim_buf_is_valid(server.buffer) then
        server.buffer = vim.api.nvim_create_buf(false, true)
        vim.bo[server.buffer].buftype = "nofile"
        vim.bo[server.buffer].bufhidden = "hide"
        vim.bo[server.buffer].swapfile = false
        vim.bo[server.buffer].filetype = "log"
        vim.b[server.buffer].react_preview_root = root
        add_log(server, {})
    end
    vim.cmd("botright vsplit")
    vim.api.nvim_win_set_buf(0, server.buffer)
    vim.api.nvim_win_set_width(0, math.max(40, math.floor(vim.o.columns * 0.35)))
end

function M.status()
    local root = project_root()
    local server = root and servers[root]
    if not server then
        notify("No preview has been started for this project", vim.log.levels.WARN)
        return
    end
    notify((live(server.job) and "Running: " or "Stopped: ") .. server.url)
    return server
end

function M.stop(root)
    root = root or project_root()
    local server = root and servers[root]
    if not server then
        notify("No preview is running for this project", vim.log.levels.WARN)
        return
    end
    server.stopping = true
    if server.timer then
        server.timer:stop()
        server.timer:close()
        server.timer = nil
    end
    if live(server.installing) then
        vim.fn.jobstop(server.installing)
    end
    if live(server.job) then
        vim.fn.jobstop(server.job)
    end
    servers[root] = nil
    notify("Stopped React preview for " .. vim.fs.basename(root))
end

function M.setup(options)
    config = vim.tbl_extend("force", config, options or {})
    vim.api.nvim_create_user_command("ReactPreview", M.open, {
        desc = "Start the React dev server and open a live browser pane",
    })
    vim.api.nvim_create_user_command("ReactPreviewLogs", M.logs, {
        desc = "Show React dev server output",
    })
    vim.api.nvim_create_user_command("ReactPreviewStatus", M.status, {
        desc = "Show the React preview URL and server status",
    })
    vim.api.nvim_create_user_command("ReactPreviewStop", function() M.stop() end, {
        desc = "Stop the React dev server",
    })
    vim.keymap.set("n", "<leader>rv", M.open, { desc = "React live preview" })
    vim.keymap.set("n", "<leader>rl", M.logs, { desc = "React preview logs" })
    vim.keymap.set("n", "<leader>rs", function() M.stop() end, { desc = "Stop React preview" })
    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = vim.api.nvim_create_augroup("ReactKitPreview", { clear = true }),
        callback = function()
            for root in pairs(servers) do
                M.stop(root)
            end
        end,
    })
end

return M
