vim.cmd("packadd packer.nvim")
vim.cmd("filetype plugin indent on")
vim.cmd("syntax enable")

require("n.plugins.config.web_syntax")

return require("packer").startup(function(use)
    -- Plugin manager and editing tools
    use("wbthomason/packer.nvim")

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

    -- Web syntax and editing support
    use({
        "nvim-treesitter/nvim-treesitter",
        branch = "master",
        run = function()
            require("nvim-treesitter.install").update({ with_sync = true })()
        end,
        config = function()
            require("n.plugins.config.treesitter")
        end,
    })

    use({
        "windwp/nvim-ts-autotag",
        config = function()
            require("n.plugins.config.autotag")
        end,
    })

    use({
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        config = function()
            require("n.plugins.config.autopairs")
        end,
    })

    -- Language tooling
    use({
        "mason-org/mason-lspconfig.nvim",
        requires = {
            { "mason-org/mason.nvim" },
            { "neovim/nvim-lspconfig" },
        },
        config = function()
            require("n.plugins.config.lsp")
        end,
    })

    -- Completion and formatting
    use({
        "saghen/blink.cmp",
        tag = "v1.10.2",
        requires = {
            { "rafamadriz/friendly-snippets" },
        },
        config = function()
            require("n.plugins.config.completion")
        end,
    })

    use({
        "stevearc/conform.nvim",
        config = function()
            require("n.plugins.config.formatting")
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
