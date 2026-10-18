if vim.fn.executable("clangd") ~= 1 then
    vim.notify(
        "C++ diagnostics are unavailable because clangd was not found",
        vim.log.levels.WARN
    )
    return
end

-- nvim-lspconfig provides the clangd defaults. Enabling it makes clangd attach
-- to C and C++ buffers; the shared diagnostic configuration then supplies the
-- same inline errors, signs, underlines, and floating details used for TS/React.
vim.lsp.enable("clangd")
