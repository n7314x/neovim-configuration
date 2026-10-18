vim.cmd("packadd packer.nvim")
vim.cmd("filetype plugin indent on")
vim.cmd("syntax enable")

return require("packer").startup(function(use)
    -- Plugin manager and editing tools
    use("wbthomason/packer.nvim")

    -- Installed with the normal plugin set, but loaded only by `nvim lat ...`.
    use({
        "lervag/vimtex",
        opt = true,
        commit = "997878de3c0c1a6a73326375744ebc483cb65823",
    })

    use({
        "L3MON4D3/LuaSnip",
        opt = true,
        tag = "v2.5.0",
    })

    use({
        "mbbill/undotree",
        config = function()
            require("n.plugins.config.undotree")
        end,
    })

    use({
        "folke/flash.nvim",
        config = function()
            require("n.plugins.config.flash")
        end,
    })

    use({
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        config = function()
            require("n.plugins.config.autopairs")
        end,
    })

    use({
        "nvim-treesitter/nvim-treesitter",
        branch = "main",
        run = ":TSUpdate",
    })

    -- React, TypeScript, Tailwind, completion, and formatting
    use({
        vim.fn.stdpath("config") .. "/react-kit.nvim",
        requires = {
            { "windwp/nvim-ts-autotag" },
            { "mason-org/mason.nvim" },
            { "mason-org/mason-lspconfig.nvim" },
            { "neovim/nvim-lspconfig" },
            {
                "saghen/blink.cmp",
                tag = "v1.10.2",
                requires = { { "rafamadriz/friendly-snippets" } },
            },
            { "stevearc/conform.nvim" },
        },
        config = function()
            require("n.plugins.config.treesitter_main")
            require("react-kit").setup({
                formatting = { format_on_save = false },
            })
        end,
    })

    -- Git and interface
    use({
        "lewis6991/gitsigns.nvim",
        requires = {
            { "nvim-lua/plenary.nvim" },
        },
        config = function()
            require("n.plugins.config.gitsigns")
        end,
    })

    use({
        "catppuccin/nvim",
        as = "catppuccin",
        config = function()
            require("n.plugins.config.catppuccin")
        end,
    })

    use({
        "folke/snacks.nvim",
        tag = "v2.31.0",
        after = "catppuccin",
        config = function()
            require("n.plugins.config.snacks")
        end,
    })

    use({
        "akinsho/bufferline.nvim",
        tag = "v4.9.1",
        after = "catppuccin",
        requires = {
            "nvim-tree/nvim-web-devicons",
        },
        config = function()
            require("n.plugins.config.bufferline")
        end,
    })

    use({
        "folke/which-key.nvim",
        tag = "v3.17.0",
        after = "catppuccin",
        config = function()
            require("n.plugins.config.which_key")
        end,
    })

    use({
        "nvim-lualine/lualine.nvim",
        requires = {
            "nvim-tree/nvim-web-devicons",
        },
        config = function()
            require("n.plugins.config.lualine")
        end,
    })

    use({
        "goolord/alpha-nvim",
        requires = {
            "nvim-tree/nvim-web-devicons",
        },
        config = function()
            require("n.plugins.config.dashboard")
        end,
    })

    use({
        "nvim-neo-tree/neo-tree.nvim",
        branch = "v3.x",
        requires = {
            "nvim-lua/plenary.nvim",
            "nvim-tree/nvim-web-devicons",
            "MunifTanjim/nui.nvim",
        },
        config = function()
            require("n.plugins.config.neo_tree")
        end,
    })

    use({
        "sphamba/smear-cursor.nvim",
        config = function()
            require("n.plugins.config.smear")
        end,
    })
end)
