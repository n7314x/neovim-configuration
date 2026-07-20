-- Archived pre-web Treesitter configuration (not loaded by Neovim).
require("nvim-treesitter.configs").setup({
    ensure_installed = {
        "lua",
        "vim",
        "vimdoc",
        "query",
        "cpp",
        "c",
    },

    sync_install = false,
    auto_install = true,

    highlight = {
        enable = true,
    },

    indent = {
        enable = true,
    },
})
