require("conform").setup({
    formatters_by_ft = {
        html = { "prettier" },
        css = { "prettier" },
        scss = { "prettier" },
        javascript = { "prettier" },
        javascriptreact = { "prettier" },
        typescript = { "prettier" },
        typescriptreact = { "prettier" },
        json = { "prettier" },
    },
    format_on_save = {
        timeout_ms = 2000,
        lsp_format = "fallback",
    },
})
