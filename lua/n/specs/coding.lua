return {
    {
        dir = vim.fn.stdpath("config") .. "/react-kit.nvim",
        name = "react-kit.nvim",
        lazy = false,
        dependencies = {
            {
                "saghen/blink.cmp",
                version = "1.*",
                dependencies = { "rafamadriz/friendly-snippets" },
            },
            "windwp/nvim-ts-autotag",
            "mason-org/mason.nvim",
            "mason-org/mason-lspconfig.nvim",
            "neovim/nvim-lspconfig",
            "nvim-treesitter/nvim-treesitter",
        },
        config = function()
            require("n.core.lsp").setup()
            require("react-kit").setup({
                -- The TypeScript palette owns these filetype-specific groups.
                highlight_links = {
                    ["@lsp.type.class.typescriptreact"] = false,
                    ["@lsp.type.interface.typescriptreact"] = false,
                    ["@lsp.type.property.typescriptreact"] = false,
                },
                completion = {
                    config = {
                        enabled = function()
                            return not vim.b.large_file
                        end,
                        keymap = { preset = "super-tab" },
                        completion = {
                            documentation = {
                                auto_show = true,
                                auto_show_delay_ms = 250,
                            },
                            menu = {
                                border = "rounded",
                            },
                        },
                        signature = {
                            enabled = true,
                            window = { border = "rounded" },
                        },
                    },
                },
                formatting = {
                    enabled = false,
                },
                lsp = {
                    -- These add requests and decorations after every edit.
                    -- <leader>ci still toggles inlay hints when wanted.
                    inlay_hints = false,
                    document_colors = { enabled = false },
                    mason = {
                        -- Keep installed servers available without retrying failed
                        -- downloads on every startup. Install new ones via :Mason.
                        ensure_installed = {},
                    },
                    servers = {
                        ts_ls = {
                            init_options = {
                                -- This machine has 2.7 GiB of RAM. Avoid a
                                -- second TypeScript process for syntax work.
                                tsserver = { useSyntaxServer = "never" },
                                preferences = {
                                    -- Keep source auto-imports without indexing
                                    -- every dependency for auto-import suggestions.
                                    includePackageJsonAutoImports = "off",
                                },
                            },
                        },
                        tailwindcss = {
                            settings = {
                                tailwindCSS = {
                                    colorDecorators = false,
                                    files = {
                                        exclude = {
                                            "**/.git/**", "**/node_modules/**",
                                            "**/.next/**", "**/out/**", "**/build/**",
                                            "**/dist/**", "**/coverage/**",
                                            "**/public/uploads/**", "**/logs/**",
                                        },
                                    },
                                },
                            },
                        },
                        bashls = {},
                        clangd = {
                            cmd = {
                                "clangd",
                                "--background-index",
                                "--clang-tidy",
                                "--completion-style=detailed",
                                "--header-insertion=iwyu",
                            },
                        },
                        jsonls = {},
                        lua_ls = {
                            settings = {
                                Lua = {
                                    completion = { callSnippet = "Replace" },
                                    diagnostics = { globals = { "vim", "Snacks" } },
                                    hint = { enable = true },
                                    workspace = { checkThirdParty = false },
                                },
                            },
                        },
                        pyright = {},
                    },
                },
                diagnostics = {
                    severity_sort = true,
                    update_in_insert = false,
                    underline = true,
                    signs = {
                        text = {
                            [vim.diagnostic.severity.ERROR] = " ",
                            [vim.diagnostic.severity.WARN] = " ",
                            [vim.diagnostic.severity.INFO] = " ",
                            [vim.diagnostic.severity.HINT] = "󰌵 ",
                        },
                    },
                    virtual_text = {
                        spacing = 3,
                        source = "if_many",
                        prefix = "●",
                    },
                    float = {
                        border = "rounded",
                        source = "if_many",
                        header = "",
                        prefix = "",
                    },
                },
            })
        end,
    },

    {
        "stevearc/conform.nvim",
        event = { "BufWritePre" },
        cmd = { "ConformInfo" },
        keys = {
            {
                "<leader>cf",
                function()
                    require("conform").format({
                        async = true,
                        lsp_format = "fallback",
                        timeout_ms = 2000,
                    })
                end,
                mode = { "n", "v" },
                desc = "Format buffer",
            },
        },
        opts = {
            notify_on_error = true,
            formatters_by_ft = {
                bash = { "shfmt" },
                c = { "clang_format" },
                cpp = { "clang_format" },
                css = { "prettierd", "prettier", stop_after_first = true },
                html = { "prettierd", "prettier", stop_after_first = true },
                javascript = { "prettierd", "prettier", stop_after_first = true },
                javascriptreact = { "prettierd", "prettier", stop_after_first = true },
                json = { "prettierd", "prettier", stop_after_first = true },
                jsonc = { "prettierd", "prettier", stop_after_first = true },
                lua = { "stylua" },
                markdown = { "prettierd", "prettier", stop_after_first = true },
                python = { "ruff_format", "black", stop_after_first = true },
                scss = { "prettierd", "prettier", stop_after_first = true },
                typescript = { "prettierd", "prettier", stop_after_first = true },
                typescriptreact = { "prettierd", "prettier", stop_after_first = true },
                yaml = { "prettierd", "prettier", stop_after_first = true },
            },
        },
    },

    {
        "mason-org/mason.nvim",
        cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall" },
        keys = {
            { "<leader>cm", "<cmd>Mason<cr>", desc = "Mason" },
        },
        opts = {
            ui = {
                border = "rounded",
                icons = {
                    package_installed = "✓",
                    package_pending = "➜",
                    package_uninstalled = "✗",
                },
            },
        },
    },

    {
        "L3MON4D3/LuaSnip",
        version = "v2.*",
        build = "make install_jsregexp",
        lazy = true,
    },

    {
        "lervag/vimtex",
        name = "vimtex",
        -- The next VimTeX revision raised its floor to Neovim 0.12.4;
        -- this machine currently runs 0.12.3.
        commit = "997878de3c0c1a6a73326375744ebc483cb65823",
        lazy = true,
        enabled = function()
            return vim.g.latex_mode == true
        end,
    },
}
