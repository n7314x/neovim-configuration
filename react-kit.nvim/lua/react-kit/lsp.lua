local actions = require("react-kit.actions")

local M = {}

local function is_react_filetype(filetypes, bufnr)
    return vim.tbl_contains(filetypes, vim.bo[bufnr].filetype)
end

local function completion_capabilities(config)
    local capabilities = vim.lsp.protocol.make_client_capabilities()
    capabilities.textDocument.completion.completionItem.snippetSupport = true

    if config.completion.enabled then
        local ok, blink = pcall(require, "blink.cmp")
        if ok then
            capabilities = blink.get_lsp_capabilities(capabilities)
        end
    end

    return capabilities
end

local function setup_mason(config)
    if not config.lsp.mason.enabled then
        return
    end

    local mason_ok, mason = pcall(require, "mason")
    local bridge_ok, mason_lspconfig = pcall(require, "mason-lspconfig")
    if not mason_ok or not bridge_ok then
        vim.notify("react-kit.nvim: Mason integration is unavailable", vim.log.levels.WARN)
        return
    end

    mason.setup({})
    mason_lspconfig.setup({
        ensure_installed = config.lsp.mason.ensure_installed,
        automatic_enable = false,
    })
end

local function setup_attach(config)
    local group = vim.api.nvim_create_augroup("ReactKitLsp", { clear = true })

    vim.api.nvim_create_autocmd("LspAttach", {
        group = group,
        desc = "Set up react-kit.nvim buffer features",
        callback = function(event)
            if vim.b[event.buf].large_file then
                return
            end

            local client = vim.lsp.get_client_by_id(event.data.client_id)
            if not client then
                return
            end

            local react_buffer = is_react_filetype(config.filetypes, event.buf)

            if react_buffer and not vim.b[event.buf].react_kit_keymaps then
                actions.set_keymaps(event.buf, config)
                vim.b[event.buf].react_kit_keymaps = true
            end

            if
                react_buffer
                and config.lsp.inlay_hints
                and client:supports_method("textDocument/inlayHint", event.buf)
            then
                vim.lsp.inlay_hint.enable(true, { bufnr = event.buf })
            end

            local colors = config.lsp.document_colors
            if client:supports_method("textDocument/documentColor", event.buf) then
                vim.lsp.document_color.enable(colors.enabled, { bufnr = event.buf }, {
                    style = colors.style,
                })
            end

            if config.lsp.on_attach then
                config.lsp.on_attach(client, event.buf)
            end
        end,
    })
end

function M.setup(config)
    if not config.lsp.enabled then
        return
    end

    setup_mason(config)
    setup_attach(config)
    vim.diagnostic.config(config.diagnostics)

    local capabilities = completion_capabilities(config)
    for name, server in pairs(config.lsp.servers) do
        if server ~= false then
            local server_config = vim.tbl_deep_extend("force", {
                capabilities = capabilities,
            }, server)
            vim.lsp.config(name, server_config)
            vim.lsp.enable(name)
        end
    end
end

return M
