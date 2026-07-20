require("neo-tree").setup({
    close_if_last_window = true,

    popup_border_style = "rounded",

    enable_git_status = true,
    enable_diagnostics = true,

    default_component_configs = {
        indent = {
            indent_size = 2,
            padding = 1,
            with_markers = true,
            indent_marker = "│",
            last_indent_marker = "└",
            highlight = "NeoTreeIndentMarker",
        },

        icon = {
            folder_closed = "󰉋",
            folder_open = "󰝰",
            folder_empty = "󰉖",
            default = "󰈙",
        },

        modified = {
            symbol = "●",
        },

        git_status = {
            symbols = {
                added = "✚",
                modified = "",
                deleted = "✖",
                renamed = "󰁕",
                untracked = "",
                ignored = "",
                unstaged = "󰄱",
                staged = "",
                conflict = "",
            },
        },
    },

    window = {
        position = "left",
        width = 34,

        mappings = {
            ["<space>"] = "none",
            ["<CR>"] = "open",
            ["l"] = "open",
            ["h"] = "close_node",
            ["P"] = {
                "toggle_preview",
                config = {
                    use_float = true,
                    use_image_nvim = false,
                },
            },
            ["a"] = {
                "add",
                config = {
                    show_path = "relative",
                },
            },
            ["A"] = {
                "add_directory",
                config = {
                    show_path = "relative",
                },
            },
            ["d"] = "delete",
            ["r"] = "rename",
            ["y"] = "copy_to_clipboard",
            ["x"] = "cut_to_clipboard",
            ["p"] = "paste_from_clipboard",
            ["q"] = "close_window",
        },
    },

    filesystem = {
        bind_to_cwd = true,
        follow_current_file = {
            enabled = true,
        },

        use_libuv_file_watcher = true,

        filtered_items = {
            visible = false,
            hide_dotfiles = false,
            hide_gitignored = false,

            hide_by_name = {
                ".git",
            },

            never_show = {
                ".DS_Store",
            },
        },
    },

    buffers = {
        follow_current_file = {
            enabled = true,
        },
    },
})

vim.api.nvim_create_autocmd("VimEnter", {
    callback = function()
        local path = vim.fn.argv(0)

        if path ~= "" and vim.fn.isdirectory(path) == 1 then
            require("neo-tree.command").execute({
                action = "show",
                source = "filesystem",
                position = "left",
                dir = path,
            })
        end
    end,
})
