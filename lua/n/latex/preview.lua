local M = {}

local servers = {}
local fallback_port = 8765
local screen_height = "36in" -- Well below TeX's 16384pt dimension limit.

local function valid_port(value)
    if type(value) ~= "string" or not value:match("^%d+$") then
        return nil
    end
    local port = tonumber(value)
    if port and port >= 1 and port <= 65535 then
        return port
    end
end

local function server_responds(url)
    vim.fn.system({
        "curl", "--fail", "--silent", "--max-time", "1",
        url .. "/health",
    })
    return vim.v.shell_error == 0
end

local function available()
    local root = "/usr/share/javascript/pdf"
    return vim.fn.executable("python3") == 1
        and vim.fn.executable("synctex") == 1
        and vim.fn.executable("curl") == 1
        and vim.fn.filereadable(root .. "/web/viewer.html") == 1
        and vim.fn.filereadable(root .. "/build/pdf.js") == 1
end

local function browser_opener()
    if vim.fn.executable("garcon-url-handler") == 1 then
        return "garcon-url-handler"
    end
    if vim.fn.executable("xdg-open") == 1 then
        return "xdg-open"
    end
end

local function project_source()
    local state = vim.b.vimtex
    if not state or not state.root or not state.name then
        return nil
    end
    return vim.fs.normalize(state.root .. "/" .. state.name .. ".tex"), state.root
end

local function screen_build(source)
    local directory = vim.fn.stdpath("cache") .. "/latex-screen/" .. vim.fn.sha256(source):sub(1, 16)
    vim.fn.mkdir(directory, "p")
    local wrapper = directory .. "/screen.tex"
    local pdf = directory .. "/screen.pdf"
    -- The hook runs after the source preamble, so its own geometry settings
    -- cannot override the preview layout. Input keeps SyncTeX tied to source.
    local input = source:gsub("\\", "/")
    local contents = {
        "\\makeatletter",
        "\\AddToHook{begindocument/before}{%",
        "  \\@ifpackageloaded{geometry}{}{\\RequirePackage{geometry}}%",
        "  \\geometry{paperwidth=8.5in,paperheight=" .. screen_height
            .. ",left=.65in,right=.65in,top=.55in,bottom=.55in}%",
        "  \\pagestyle{empty}\\pagenumbering{gobble}%",
        "}",
        "\\makeatother",
        "\\input{\\detokenize{" .. input .. "}}",
    }
    if vim.fn.filereadable(wrapper) ~= 1
        or table.concat(vim.fn.readfile(wrapper), "\n") ~= table.concat(contents, "\n") then
        vim.fn.writefile(contents, wrapper)
    end
    return pdf, wrapper
end

local function start_compiler(server, wrapper, root, pdf)
    if server.compiler and vim.fn.jobwait({ server.compiler }, 0)[1] == -1 then
        return true
    end
    local output_dir = vim.fn.fnamemodify(pdf, ":h")
    server.compiler = vim.fn.jobstart({
        "latexmk", "-pdf", "-pvc", "-view=none", "-f", "-file-line-error",
        "-synctex=1", "-interaction=nonstopmode",
        "-output-directory=" .. output_dir, wrapper,
    }, { cwd = root })
    return server.compiler > 0
end

local function start_server(pdf, wrapper, root)
    local existing = servers[pdf]
    if existing and vim.fn.jobwait({ existing.job }, 0)[1] == -1
        and server_responds(existing.url) then
        if not start_compiler(existing, wrapper, root, pdf) then
            return nil, "Could not start the screen-preview latexmk compiler"
        end
        return existing.url
    end
    if existing then
        if existing.compiler and vim.fn.jobwait({ existing.compiler }, 0)[1] == -1 then
            vim.fn.jobstop(existing.compiler)
        end
        if vim.fn.jobwait({ existing.job }, 0)[1] == -1 then
            vim.fn.jobstop(existing.job)
        end
        vim.fn.delete(existing.port_file)
        servers[pdf] = nil
    end

    local port_file = vim.fn.tempname()
    local script = vim.fn.stdpath("config") .. "/lua/n/latex/preview_server.py"
    local errors = {}
    local job = vim.fn.jobstart({
        "python3", script,
        "--pdf", pdf,
        "--editor", vim.v.servername,
        "--parent-pid", tostring(vim.fn.getpid()),
        "--port-file", port_file,
        "--fallback-port", tostring(fallback_port),
    }, {
        on_stderr = function(_, data)
            for _, line in ipairs(data) do
                if line ~= "" then
                    errors[#errors + 1] = line
                end
            end
        end,
    })
    if job <= 0 then
        return nil, "Could not start the local PDF preview server"
    end

    local url
    vim.wait(3000, function()
        if vim.fn.filereadable(port_file) == 1 then
            local port = valid_port(vim.fn.readfile(port_file)[1])
            if port then
                local candidate = "http://127.0.0.1:" .. port
                if server_responds(candidate) then
                    url = candidate
                    return true
                end
            end
        end
        return vim.fn.jobwait({ job }, 0)[1] ~= -1
    end, 25)
    if not url then
        vim.fn.jobstop(job)
        vim.fn.delete(port_file)
        local detail = errors[#errors]
        return nil, "The local PDF preview server did not start"
            .. (detail and (": " .. detail) or " (no valid port or health response)")
    end

    servers[pdf] = { job = job, url = url, port_file = port_file }
    if not start_compiler(servers[pdf], wrapper, root, pdf) then
        vim.fn.jobstop(job)
        vim.fn.delete(port_file)
        servers[pdf] = nil
        return nil, "Could not start the screen-preview latexmk compiler"
    end
    return url
end

local function send_forward(url, pdf, position)
    if vim.fn.filereadable(pdf) ~= 1 then
        return false
    end

    local request = vim.json.encode(position)
    vim.fn.jobstart({
        "curl", "--silent", "--show-error", "--max-time", "4",
        "--request", "POST", "--header", "Content-Type: application/json",
        "--data-binary", request, url .. "/forward",
    })
    return true
end

local function forward_when_ready(pdf, attempts)
    local server = servers[pdf]
    if not server or not server.pending_forward then
        return
    end
    if send_forward(server.url, pdf, server.pending_forward) then
        server.pending_forward = false
    elseif attempts > 0 then
        vim.defer_fn(function()
            forward_when_ready(pdf, attempts - 1)
        end, 500)
    end
end

function M.open()
    if not available() then
        vim.notify(
            "LaTeX preview needs python3, curl, synctex and Debian's libjs-pdf package",
            vim.log.levels.ERROR
        )
        return
    end

    local opener = browser_opener()
    if not opener then
        vim.notify("No browser URL opener is available", vim.log.levels.ERROR)
        return
    end

    if vim.fn.executable("latexmk") ~= 1 then
        vim.notify("LaTeX preview needs latexmk", vim.log.levels.ERROR)
        return
    end

    local source, root = project_source()
    if not source or vim.fn.filereadable(source) ~= 1 then
        vim.notify("Open a saved VimTeX .tex document first", vim.log.levels.WARN)
        return
    end
    local pdf, wrapper = screen_build(source)

    local url, error_message = start_server(pdf, wrapper, root)
    if not url then
        vim.notify(error_message, vim.log.levels.ERROR)
        return
    end

    local cursor = vim.api.nvim_win_get_cursor(0)
    local position = {
        source = vim.api.nvim_buf_get_name(0),
        line = cursor[1],
        column = cursor[2] + 1,
    }
    if not send_forward(url, pdf, position) then
        servers[pdf].pending_forward = position
        forward_when_ready(pdf, 60)
    end
    -- PDF.js waits for the polling client to open the first available build.
    local preview_url = url .. "/web/viewer.html?file="
    local browser_job = vim.fn.jobstart({ opener, preview_url })
    if browser_job <= 0 then
        vim.notify("Could not open the ChromeOS browser preview", vim.log.levels.ERROR)
    end
end

function M.on_compile()
    local source = project_source()
    local pdf = source and (vim.fn.stdpath("cache") .. "/latex-screen/"
        .. vim.fn.sha256(source):sub(1, 16) .. "/screen.pdf")
    local server = pdf and servers[pdf]
    if server and server.pending_forward
        and send_forward(server.url, pdf, server.pending_forward) then
        server.pending_forward = false
    end
end

function M.inverse(args)
    local source, line, column = args[1], args[2], args[3]
    vim.schedule(function()
        if not vim.g.latex_mode or vim.fn.filereadable(source) ~= 1 then
            return
        end

        local editor_window
        for _, window in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_config(window).relative == "" then
                local buffer = vim.api.nvim_win_get_buf(window)
                if vim.api.nvim_buf_get_name(buffer) == source then
                    editor_window = window
                    break
                end
                if vim.bo[buffer].filetype ~= "neo-tree" then
                    editor_window = editor_window or window
                end
            end
        end

        if editor_window then
            vim.api.nvim_set_current_win(editor_window)
        end
        local existing_buffer = vim.fn.bufnr(source)
        local ok, error_message
        if existing_buffer >= 0 then
            ok, error_message = pcall(vim.cmd, "buffer " .. existing_buffer)
        else
            ok, error_message = pcall(vim.cmd, "edit " .. vim.fn.fnameescape(source))
        end
        if not ok then
            vim.notify("Inverse SyncTeX: " .. error_message, vim.log.levels.WARN)
            return
        end
        vim.api.nvim_win_set_cursor(0, { math.max(1, line), math.max(0, column - 1) })
        vim.cmd("normal! zz")
    end)
    return 1
end

function M.stop_all()
    for pdf, server in pairs(servers) do
        if server.compiler and vim.fn.jobwait({ server.compiler }, 0)[1] == -1 then
            vim.fn.jobstop(server.compiler)
        end
        if vim.fn.jobwait({ server.job }, 0)[1] == -1 then
            vim.fn.jobstop(server.job)
        end
        vim.fn.delete(server.port_file)
        servers[pdf] = nil
    end
end

return M
