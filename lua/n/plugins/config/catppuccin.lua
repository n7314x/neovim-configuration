local color_utils = require("catppuccin.utils.colors")

require("catppuccin").setup({
    flavour = "mocha",
    transparent_background = false,
    custom_highlights = function(colors)
        return {
            DiagnosticLineError = {
                bg = color_utils.blend(colors.red, colors.base, 0.12),
            },
        }
    end,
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
