local M = {}

local function notify(message, level)
    vim.notify(message, level or vim.log.levels.INFO, { title = "react-kit.nvim" })
end

local function execute_action(client, bufnr, action)
    if action.edit then
        vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
    end

    local command = action.command
    if type(command) == "table" then
        client:exec_cmd(command, { bufnr = bufnr })
    elseif type(command) == "string" then
        client:exec_cmd({
            title = action.title,
            command = command,
            arguments = action.arguments,
        }, { bufnr = bufnr })
    end
end

local function resolve_and_execute(client, bufnr, action)
    if action.edit or action.command or not client:supports_method("codeAction/resolve", bufnr) then
        execute_action(client, bufnr, action)
        return
    end

    client:request("codeAction/resolve", action, function(err, resolved)
        if err then
            notify("Could not resolve organize-imports action: " .. err.message, vim.log.levels.ERROR)
            return
        end
        execute_action(client, bufnr, resolved)
    end, bufnr)
end

function M.organize_imports(bufnr)
    bufnr = bufnr or vim.api.nvim_get_current_buf()

    local client
    for _, candidate in ipairs(vim.lsp.get_clients({
        bufnr = bufnr,
        method = "textDocument/codeAction",
    })) do
        if candidate.name == "ts_ls" or candidate.name == "vtsls" or candidate.name == "tsgo" then
            client = candidate
            break
        end
    end

    if not client then
        notify("No TypeScript language server is attached", vim.log.levels.WARN)
        return
    end

    local params = vim.lsp.util.make_range_params(0, client.offset_encoding)
    params.context = {
        diagnostics = {},
        only = { "source.organizeImports" },
        triggerKind = vim.lsp.protocol.CodeActionTriggerKind.Invoked,
    }

    client:request("textDocument/codeAction", params, function(err, actions)
        if err then
            notify("Could not organize imports: " .. err.message, vim.log.levels.ERROR)
            return
        end

        for _, action in ipairs(actions or {}) do
            local kind = action.kind or ""
            if vim.startswith(kind, "source.organizeImports") or action.title:lower():find("organize imports", 1, true) then
                resolve_and_execute(client, bufnr, action)
                return
            end
        end

        notify("No organize-imports action is available", vim.log.levels.WARN)
    end, bufnr)
end

function M.format(bufnr, config)
    bufnr = bufnr or vim.api.nvim_get_current_buf()
    local ok, conform = pcall(require, "conform")

    if ok then
        conform.format({
            bufnr = bufnr,
            async = true,
            timeout_ms = config.formatting.timeout_ms,
            lsp_format = config.formatting.lsp_format,
        })
        return
    end

    vim.lsp.buf.format({ bufnr = bufnr, async = true })
end

function M.toggle_inlay_hints(bufnr)
    bufnr = bufnr or vim.api.nvim_get_current_buf()
    local filter = { bufnr = bufnr }
    vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(filter), filter)
end

local function map(mode, lhs, rhs, bufnr, desc)
    if lhs == false or lhs == nil then
        return
    end
    vim.keymap.set(mode, lhs, rhs, {
        buffer = bufnr,
        silent = true,
        desc = "React: " .. desc,
    })
end

function M.set_keymaps(bufnr, config)
    local keys = config.keymaps

    map("n", keys.definition, vim.lsp.buf.definition, bufnr, "go to definition")
    map("n", keys.declaration, vim.lsp.buf.declaration, bufnr, "go to declaration")
    map("n", keys.references, vim.lsp.buf.references, bufnr, "list references")
    map("n", keys.hover, vim.lsp.buf.hover, bufnr, "hover documentation")
    map("i", keys.signature_help, vim.lsp.buf.signature_help, bufnr, "signature help")
    map("n", keys.rename, vim.lsp.buf.rename, bufnr, "rename symbol")
    map({ "n", "x" }, keys.code_action, vim.lsp.buf.code_action, bufnr, "code action")
    map("n", keys.organize_imports, function()
        M.organize_imports(bufnr)
    end, bufnr, "organize imports")
    map("n", keys.format, function()
        M.format(bufnr, config)
    end, bufnr, "format buffer")
    map("n", keys.diagnostics, vim.diagnostic.open_float, bufnr, "line diagnostics")
    map("n", keys.inlay_hints, function()
        M.toggle_inlay_hints(bufnr)
    end, bufnr, "toggle inlay hints")
    map("n", keys.previous_diagnostic, function()
        vim.diagnostic.jump({ count = -1, float = true })
    end, bufnr, "previous diagnostic")
    map("n", keys.next_diagnostic, function()
        vim.diagnostic.jump({ count = 1, float = true })
    end, bufnr, "next diagnostic")
end

return M
