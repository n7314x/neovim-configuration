require("catppuccin").setup({
    flavour = "mocha",
    transparent_background = false,
    styles = {
        comments = { "italic" },
        conditionals = { "italic" },
        functions = { "bold" },
        keywords = { "italic" },
    },
    integrations = {
        cmp = true,
        treesitter = true,
        native_lsp = {
            enabled = true,
        },
        mason = true,
        which_key = true,
    },
})

vim.cmd.colorscheme("catppuccin")
