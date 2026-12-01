local M = {}

local inlay_hints = {
    enumMemberValues = { enabled = true },
    functionLikeReturnTypes = { enabled = true },
    parameterNames = {
        enabled = "literals",
        suppressWhenArgumentMatchesName = true,
    },
    parameterTypes = { enabled = true },
    propertyDeclarationTypes = { enabled = true },
    variableTypes = {
        enabled = false,
        suppressWhenTypeMatchesName = true,
    },
}

local js_ts_settings = {
    autoClosingTags = { enabled = true },
    inlayHints = inlay_hints,
    preferences = {
        importModuleSpecifier = "shortest",
        includePackageJsonAutoImports = "auto",
        jsxAttributeCompletionStyle = "auto",
        renameMatchingJsxTags = true,
    },
    suggest = {
        autoImports = true,
        completeFunctionCalls = true,
    },
    updateImportsOnFileMove = { enabled = "always" },
}

M.defaults = {
    preview = {
        enabled = true,
        open_browser = true,
    },
    filetypes = {
        "javascript",
        "javascriptreact",
        "typescript",
        "typescriptreact",
    },

    lsp = {
        enabled = true,
        inlay_hints = true,
        document_colors = {
            enabled = true,
            style = "virtual",
        },
        mason = {
            enabled = true,
            ensure_installed = {
                "ts_ls",
                "tailwindcss",
                "cssls",
                "html",
                "emmet_language_server",
            },
        },
        servers = {
            ts_ls = {
                settings = {
                    javascript = js_ts_settings,
                    typescript = js_ts_settings,
                },
            },
            tailwindcss = {
                settings = {
                    tailwindCSS = {
                        validate = true,
                        hovers = true,
                        suggestions = true,
                        colorDecorators = true,
                        codeActions = true,
                        classAttributes = {
                            "class",
                            "className",
                            "class:list",
                            "classList",
                            "ngClass",
                        },
                        classFunctions = { "clsx", "cn", "cva", "tw" },
                        lint = {
                            cssConflict = "warning",
                            invalidApply = "error",
                            invalidConfigPath = "error",
                            invalidScreen = "error",
                            invalidTailwindDirective = "error",
                            invalidVariant = "error",
                            recommendedVariantOrder = "warning",
                            suggestCanonicalClasses = "warning",
                        },
                    },
                },
            },
            cssls = {
                settings = {
                    css = { validate = true },
                    scss = { validate = true },
                    less = { validate = true },
                },
            },
            html = {},
            emmet_language_server = {
                filetypes = {
                    "css",
                    "html",
                    "javascriptreact",
                    "less",
                    "sass",
                    "scss",
                    "typescriptreact",
                },
                init_options = {
                    includeLanguages = {
                        javascriptreact = "html",
                        typescriptreact = "html",
                    },
                },
            },
        },
        on_attach = nil,
    },

    completion = {
        enabled = true,
        config = {
            keymap = { preset = "super-tab" },
            completion = {
                menu = {
                    draw = {
                        columns = {
                            { "kind_icon" },
                            { "label", "label_description", gap = 1 },
                            { "kind" },
                        },
                    },
                },
                documentation = {
                    auto_show = true,
                    auto_show_delay_ms = 300,
                },
            },
            sources = {
                default = { "lsp", "path", "snippets", "buffer" },
                providers = {
                    snippets = {
                        opts = { friendly_snippets = true },
                    },
                },
            },
            fuzzy = { implementation = "prefer_rust_with_warning" },
            signature = { enabled = true },
        },
    },

    tags = {
        enabled = true,
        enable_close = true,
        enable_rename = true,
        enable_close_on_slash = true,
    },

    formatting = {
        enabled = true,
        format_on_save = true,
        timeout_ms = 2000,
        lsp_format = "fallback",
        formatters = { "prettierd", "prettier", stop_after_first = true },
        filetypes = {
            "css",
            "html",
            "javascript",
            "javascriptreact",
            "json",
            "jsonc",
            "less",
            "markdown",
            "scss",
            "typescript",
            "typescriptreact",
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
            spacing = 2,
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

    keymaps = {
        definition = "gd",
        declaration = "gD",
        references = "gr",
        hover = "K",
        signature_help = "<C-s>",
        rename = "<leader>cr",
        code_action = "<leader>ca",
        organize_imports = "<leader>co",
        format = "<leader>cf",
        diagnostics = "<leader>cd",
        inlay_hints = "<leader>ci",
        previous_diagnostic = "[d",
        next_diagnostic = "]d",
    },

    highlights = {
        ReactKitComponent = { link = "Type" },
        ReactKitProp = { link = "Identifier" },
        ReactKitTag = { link = "Tag" },
        ReactKitInlayHint = { link = "Comment" },
    },
    highlight_links = {
        LspInlayHint = "ReactKitInlayHint",
        ["@lsp.type.class.javascriptreact"] = "ReactKitComponent",
        ["@lsp.type.class.typescriptreact"] = "ReactKitComponent",
        ["@lsp.type.interface.typescriptreact"] = "ReactKitComponent",
        ["@lsp.type.property.javascriptreact"] = "ReactKitProp",
        ["@lsp.type.property.typescriptreact"] = "ReactKitProp",
        ["@tag.javascriptreact"] = "ReactKitTag",
        ["@tag.typescriptreact"] = "ReactKitTag",
    },
}

function M.resolve(options)
    return vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), options or {})
end

return M
