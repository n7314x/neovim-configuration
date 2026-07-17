-- General interface
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.signcolumn = "yes"
vim.opt.termguicolors = true
vim.opt.showmode = false
vim.opt.laststatus = 3

-- Cleaner interface
vim.opt.cmdheight = 1
vim.opt.ruler = false
vim.opt.showcmd = false
vim.opt.fillchars = {
    eob = " ",
    fold = " ",
    foldopen = "",
    foldclose = "",
    foldsep = " ",
    diff = "╱",
}

-- Cursor changes
vim.opt.guicursor = {
    "n-v-c:block",
    "i-ci-ve:ver25",
    "r-cr:hor20",
    "o:hor50",
}

vim.opt.scrolloff = 8
vim.opt.sidescrolloff = 8
vim.opt.wrap = false

-- Catppuccin theme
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

vim.api.nvim_create_autocmd("VimEnter", {
    callback = function()
        vim.cmd.colorscheme("catppuccin")
    end,
})

-- Status line
require("lualine").setup({
    options = {
        theme = "auto",
        globalstatus = true,
        component_separators = {
            left = "│",
            right = "│",
        },
        section_separators = {
            left = "",
            right = "",
        },
        disabled_filetypes = {
            statusline = {
                "alpha",
            },
        },
    },

    sections = {
        lualine_a = {
            {
                "mode",
                fmt = function(mode)
                    return mode
                end,
            },
        },

        lualine_b = {
            "branch",
            "diff",
        },

        lualine_c = {
            {
                "filename",
                path = 1,
                symbols = {
                    modified = " ●",
                    readonly = " ",
                    unnamed = "Untitled",
                },
            },
        },

        lualine_x = {
            "diagnostics",
            "encoding",
            "filetype",
        },

        lualine_y = {
            "progress",
        },

        lualine_z = {
            "location",
        },
    },
})
