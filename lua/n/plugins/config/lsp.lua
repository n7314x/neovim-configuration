require("mason").setup({})

require("mason-lspconfig").setup({
    ensure_installed = {
        "html",
        "cssls",
        "ts_ls",
        "emmet_language_server",
    },
    automatic_enable = true,
})

vim.lsp.enable("emmet_language_server")

local severity = vim.diagnostic.severity

vim.diagnostic.config({
    severity_sort = true,
    update_in_insert = false,
    underline = true,
    signs = {
        text = {
            [severity.ERROR] = " ",
            [severity.WARN] = " ",
            [severity.INFO] = " ",
            [severity.HINT] = "󰌵 ",
        },
    },
    virtual_text = {
        spacing = 2,
        source = "if_many",
        prefix = "●",
    },
    float = {
        border = "rounded",
        source = "if_many",
        header = "",
        prefix = "",
    },
})
