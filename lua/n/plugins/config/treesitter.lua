require("nvim-treesitter.configs").setup({
    ensure_installed = {
        "html",
        "css",
        "javascript",
        "json",
    },
    sync_install = false,
    highlight = {
        enable = true,
        additional_vim_regex_highlighting = true,
    },
    indent = {
        enable = true,
    },
})
