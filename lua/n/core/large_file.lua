local M = {}

-- Keep these in one place so the cutoffs are easy to tune.
M.limits = {
    bytes = 1024 * 1024,
    lines = 20000,
    line_bytes = 20000,
}

local saved_window_options = {}

local function set_window_options(bufnr)
    for _, winid in ipairs(vim.fn.win_findbuf(bufnr)) do
        if not saved_window_options[winid] then
            saved_window_options[winid] = {
                colorcolumn = vim.wo[winid].colorcolumn,
                cursorline = vim.wo[winid].cursorline,
                foldcolumn = vim.wo[winid].foldcolumn,
                foldenable = vim.wo[winid].foldenable,
                foldmethod = vim.wo[winid].foldmethod,
                relativenumber = vim.wo[winid].relativenumber,
                signcolumn = vim.wo[winid].signcolumn,
                statuscolumn = vim.wo[winid].statuscolumn,
            }
        end

        vim.wo[winid].cursorline = false
        vim.wo[winid].relativenumber = false
        vim.wo[winid].colorcolumn = ""
        vim.wo[winid].foldcolumn = "0"
        vim.wo[winid].foldenable = false
        vim.wo[winid].foldmethod = "manual"
        vim.wo[winid].signcolumn = "no"

        -- The custom Snacks statuscolumn asks plugins for signs on every
        -- visible line. An empty local value falls back to Neovim's cheap
        -- built-in number column for this window.
        vim.wo[winid].statuscolumn = ""
    end
end

local function restore_window_options(bufnr)
    for _, winid in ipairs(vim.fn.win_findbuf(bufnr)) do
        local saved = saved_window_options[winid]
        if saved then
            for option, value in pairs(saved) do
                vim.wo[winid][option] = value
            end
            saved_window_options[winid] = nil
        end
    end
end

local function detach_expensive_features(bufnr)
    pcall(vim.treesitter.stop, bufnr)
    pcall(vim.diagnostic.enable, false, { bufnr = bufnr })
    pcall(vim.lsp.inlay_hint.enable, false, { bufnr = bufnr })
    pcall(vim.lsp.document_color.enable, false, { bufnr = bufnr })

    for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
        pcall(vim.lsp.buf_detach_client, bufnr, client.id)
    end

    local gitsigns = package.loaded.gitsigns
    if gitsigns then
        pcall(gitsigns.detach, bufnr)
    end

    local autotag = package.loaded["nvim-ts-autotag.internal"]
    if autotag then
        pcall(autotag.detach, bufnr)
    end
end

local function sync_interactive_features(bufnr)
    local should_enable = not vim.b[bufnr].large_file
    vim.o.mousemoveevent = should_enable
end

local function apply(bufnr)
    if not vim.api.nvim_buf_is_valid(bufnr) or not vim.b[bufnr].large_file then
        return
    end

    -- Buffer-local escape hatches understood by blink.cmp and our autopairs
    -- configuration.
    vim.b[bufnr].completion = false
    vim.b[bufnr].snacks_indent = false
    vim.b[bufnr].snacks_scope = false
    vim.b[bufnr].snacks_words = false
    vim.b[bufnr].miniindentscope_disable = true

    vim.bo[bufnr].syntax = ""
    vim.b[bufnr].current_syntax = "large_file"
    vim.bo[bufnr].synmaxcol = 256
    vim.bo[bufnr].indentexpr = ""
    vim.bo[bufnr].swapfile = false
    vim.bo[bufnr].undofile = false

    set_window_options(bufnr)
    detach_expensive_features(bufnr)

    if bufnr == vim.api.nvim_get_current_buf() then
        sync_interactive_features(bufnr)
    end
end

local function activate(bufnr, reason)
    if vim.b[bufnr].large_file then
        return
    end

    vim.b[bufnr].large_file = true
    vim.b[bufnr].large_file_reason = reason
    apply(bufnr)

    vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(bufnr) then
            return
        end

        -- Run once more after FileType/plugin autocmds have had a chance to
        -- attach, then explain why editor features are intentionally absent.
        apply(bufnr)
        if not vim.b[bufnr].large_file_notified then
            vim.b[bufnr].large_file_notified = true
            vim.notify(
                "Large-file mode: disabled syntax parsing, LSP, completion, Flash, git signs, and heavy UI ("
                    .. reason
                    .. ")",
                vim.log.levels.INFO,
                { title = "Neovim performance" }
            )
        end
    end)
end

local function detect_contents(bufnr)
    local line_count = vim.api.nvim_buf_line_count(bufnr)
    if line_count > M.limits.lines then
        activate(bufnr, string.format("%d lines", line_count))
        return
    end

    -- A single minified/generated line can be slow even when the total file
    -- is below the byte cutoff. Scan in chunks to avoid copying the buffer at
    -- once or making one API call per line.
    for first = 0, line_count - 1, 1000 do
        local last = math.min(first + 1000, line_count)
        for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, first, last, false)) do
            if #line > M.limits.line_bytes then
                activate(bufnr, string.format("a line exceeds %d bytes", M.limits.line_bytes))
                return
            end
        end
    end
end

function M.setup()
    local group = vim.api.nvim_create_augroup("n_large_file", { clear = true })

    vim.api.nvim_create_autocmd("BufReadPre", {
        group = group,
        callback = function(event)
            local name = vim.fs.basename(event.match)
            if
                name == "package-lock.json"
                or name == "yarn.lock"
                or name == "pnpm-lock.yaml"
                or name == "bun.lock"
                or name:match("%.min%.[cm]?js$")
                or name:match("%.min%.css$")
            then
                activate(event.buf, "generated lockfile or minified asset")
                return
            end
            local size = vim.fn.getfsize(event.match)
            if size > M.limits.bytes then
                activate(event.buf, string.format("%.1f MiB", size / 1024 / 1024))
            end
        end,
        desc = "Detect large files before reading them",
    })

    vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
        group = group,
        callback = function(event)
            if not vim.b[event.buf].large_file then
                local size = vim.fn.getfsize(event.match)
                if size > M.limits.bytes then
                    activate(event.buf, string.format("%.1f MiB", size / 1024 / 1024))
                else
                    detect_contents(event.buf)
                end
            else
                apply(event.buf)
            end
        end,
        desc = "Apply large-file performance settings",
    })

    vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
        group = group,
        callback = function(event)
            if vim.b[event.buf].large_file then
                vim.schedule(function()
                    apply(event.buf)
                end)
            end
        end,
        desc = "Keep expensive features off in large files",
    })

    vim.api.nvim_create_autocmd("BufEnter", {
        group = group,
        callback = function(event)
            vim.schedule(function()
                if not vim.api.nvim_buf_is_valid(event.buf) then
                    return
                end
                if vim.b[event.buf].large_file then
                    set_window_options(event.buf)
                else
                    restore_window_options(event.buf)
                end
                sync_interactive_features(event.buf)
            end)
        end,
        desc = "Toggle cursor animation around large files",
    })

    vim.api.nvim_create_autocmd("WinClosed", {
        group = group,
        callback = function(event)
            saved_window_options[tonumber(event.match)] = nil
        end,
        desc = "Forget saved options for closed windows",
    })

    vim.api.nvim_create_autocmd("LspAttach", {
        group = group,
        callback = function(event)
            if vim.b[event.buf].large_file then
                vim.schedule(function()
                    if vim.api.nvim_buf_is_valid(event.buf) then
                        pcall(vim.lsp.buf_detach_client, event.buf, event.data.client_id)
                    end
                end)
            end
        end,
        desc = "Prevent LSP clients from staying attached to large files",
    })

    vim.api.nvim_create_user_command("LargeFileInfo", function()
        local bufnr = vim.api.nvim_get_current_buf()
        local state = vim.b[bufnr].large_file
                and ("active: " .. (vim.b[bufnr].large_file_reason or "manually enabled"))
            or "inactive"
        vim.notify(
            string.format(
                "%s\nCutoffs: > %.1f MiB, > %d lines, or a line > %d bytes",
                state,
                M.limits.bytes / 1024 / 1024,
                M.limits.lines,
                M.limits.line_bytes
            ),
            vim.log.levels.INFO,
            { title = "Large-file mode" }
        )
    end, { desc = "Show large-file mode status and cutoffs" })
end

return M
