local M = {}

function M.setup()
    -- Batch edits while typing instead of sending every change immediately.
    vim.lsp.config("*", { flags = { debounce_text_changes = 300 } })
    local group = vim.api.nvim_create_augroup("n_lsp", { clear = true })

    vim.api.nvim_create_autocmd("LspAttach", {
        group = group,
        callback = function(event)
            if vim.b[event.buf].large_file then
                return
            end

            local client = vim.lsp.get_client_by_id(event.data.client_id)
            if not client then
                return
            end

            local function map(mode, lhs, rhs, desc)
                vim.keymap.set(mode, lhs, rhs, {
                    buffer = event.buf,
                    silent = true,
                    desc = desc,
                })
            end

            map("n", "gd", vim.lsp.buf.definition, "Go to definition")
            map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
            map("n", "gy", vim.lsp.buf.type_definition, "Go to type definition")
            map("n", "gi", vim.lsp.buf.implementation, "Go to implementation")
            map("n", "gr", vim.lsp.buf.references, "References")
            map("n", "K", vim.lsp.buf.hover, "Hover documentation")
            map("i", "<C-s>", vim.lsp.buf.signature_help, "Signature help")
            map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, "Code action")
            map("n", "<leader>cr", vim.lsp.buf.rename, "Rename symbol")
            map("n", "<leader>cl", vim.lsp.codelens.run, "Run code lens")
            map("n", "<leader>cL", vim.lsp.codelens.refresh, "Refresh code lens")

            if client:supports_method("textDocument/documentHighlight", event.buf) then
                local highlight_group = vim.api.nvim_create_augroup(
                    "n_lsp_highlight_" .. event.buf,
                    { clear = true }
                )
                vim.api.nvim_create_autocmd("CursorHold", {
                    group = highlight_group,
                    buffer = event.buf,
                    callback = vim.lsp.buf.document_highlight,
                })
                vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
                    group = highlight_group,
                    buffer = event.buf,
                    callback = vim.lsp.buf.clear_references,
                })
                vim.api.nvim_create_autocmd("LspDetach", {
                    group = highlight_group,
                    buffer = event.buf,
                    once = true,
                    callback = function()
                        vim.lsp.buf.clear_references()
                    end,
                })
            end
        end,
        desc = "Configure LSP buffer features",
    })
end

return M
