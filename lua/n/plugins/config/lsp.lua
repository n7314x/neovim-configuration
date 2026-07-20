require("mason").setup({})

require("mason-lspconfig").setup({
    ensure_installed = {
        "html",
        "cssls",
        "ts_ls",
    },
    automatic_enable = true,
})

vim.lsp.enable("emmet_language_server")
