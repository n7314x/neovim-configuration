vim.cmd([[packadd packer.nvim]])
vim.cmd("filetype plugin indent on")
vim.cmd("syntax enable")

local web_syntax = {
    html = "html",
    css = "css",
    javascript = "javascript",
    javascriptreact = "javascript",
    typescript = "typescript",
    typescriptreact = "typescript",
    json = "json",
}

local web_syntax_group = vim.api.nvim_create_augroup("web_syntax", {
    clear = true,
})

vim.api.nvim_create_autocmd({ "BufEnter", "FileType" }, {
    group = web_syntax_group,
    pattern = "*",
    callback = function(args)
        local syntax = web_syntax[vim.bo[args.buf].filetype]

        if syntax and vim.bo[args.buf].syntax == "" then
            vim.bo[args.buf].syntax = syntax
        end
    end,
})

return require("packer").startup(function(use)
    -- Packer can manage itself
    use("wbthomason/packer.nvim")

    use("mbbill/undotree")

    use({
        "nvim-telescope/telescope.nvim",
        tag = "0.1.8",
        requires = {
            { "nvim-lua/plenary.nvim" },
        },
    })

    use("folke/tokyonight.nvim")

    -- Syntax highlighting
    use({
        "nvim-treesitter/nvim-treesitter",
        branch = "master",
        run = function()
            require("nvim-treesitter.install").update({
                with_sync = true,
            })()
        end,
        config = function()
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
        end,
    })

    -- Automatically close and rename HTML tags
    use({
        "windwp/nvim-ts-autotag",
        config = function()
            require("nvim-ts-autotag").setup({
                opts = {
                    enable_close = true,
                    enable_rename = true,
                    enable_close_on_slash = true,
                },
            })
        end,
    })

    -- Automatically close brackets and quotes
    use({
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        config = function()
            require("nvim-autopairs").setup({})
        end,
    })

    -- HTML, CSS, JavaScript, and Emmet language servers
    use({
        "mason-org/mason-lspconfig.nvim",
        requires = {
            {
                "mason-org/mason.nvim",
                config = function()
                    require("mason").setup({})
                end,
            },
            { "neovim/nvim-lspconfig" },
        },
        config = function()
            require("mason-lspconfig").setup({
                ensure_installed = {
                    "html",
                    "cssls",
                    "ts_ls",
                },
                automatic_enable = true,
            })

            vim.lsp.enable("emmet_language_server")
        end,
    })

    -- Autocomplete and snippets
    use({
        "saghen/blink.cmp",
        tag = "v1.10.2",
        requires = {
            { "rafamadriz/friendly-snippets" },
        },
        config = function()
            require("blink.cmp").setup({
                keymap = {
                    preset = "super-tab",
                },
                completion = {
                    documentation = {
                        auto_show = true,
                        auto_show_delay_ms = 300,
                    },
                },
                sources = {
                    default = {
                        "lsp",
                        "path",
                        "snippets",
                        "buffer",
                    },
                },
                fuzzy = {
                    implementation = "prefer_rust_with_warning",
                },
            })
        end,
    })

    -- Format web files with Prettier when saving
    use({
        "stevearc/conform.nvim",
        config = function()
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
        end,
    })

    use({
        "ThePrimeagen/harpoon",
        branch = "harpoon2",
        requires = {
            { "nvim-lua/plenary.nvim" },
        },
    })

    use({
        "lewis6991/gitsigns.nvim",
        requires = {
            { "nvim-lua/plenary.nvim" },
        },
    })

	use({
		"catppuccin/nvim",
		as = "catppuccin",
	})

	use({
		"nvim-lualine/lualine.nvim",
		requires = {
			"nvim-tree/nvim-web-devicons",
		},
	})

	use({
		"goolord/alpha-nvim",
		requires = {
			"nvim-tree/nvim-web-devicons",
		},
	})

	use({
		"nvim-neo-tree/neo-tree.nvim",
		branch = "v3.x",
		requires = {
			"nvim-lua/plenary.nvim",
			"nvim-tree/nvim-web-devicons",
			"MunifTanjim/nui.nvim",
		},
	})
end)
