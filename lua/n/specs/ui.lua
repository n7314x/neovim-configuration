return {
    {
        "folke/tokyonight.nvim",
        lazy = false,
        priority = 1000,
        opts = {
            style = "night",
            light_style = "day",
            transparent = false,
            terminal_colors = true,
            styles = {
                comments = { italic = true },
                keywords = { italic = true },
                functions = { bold = true },
                sidebars = "dark",
                floats = "dark",
            },
            on_highlights = function(highlights, colors)
                require("n.plugins.config.typescript_colors")(highlights, colors)
                highlights.CursorLineNr = { fg = colors.orange, bold = true }
                highlights.FloatBorder = { fg = colors.blue, bg = colors.bg_float }
                highlights.WinSeparator = { fg = colors.blue7 }
            end,
        },
        config = function(_, opts)
            require("tokyonight").setup(opts)
            vim.cmd.colorscheme("tokyonight-night")
        end,
    },

    {
        "folke/snacks.nvim",
        lazy = false,
        priority = 1000,
        dependencies = { "nvim-tree/nvim-web-devicons" },
        config = function(_, opts)
            require("snacks").setup(opts)
            require("snacks.picker.config").setup()
            require("n.plugins.config.explorer_state").setup()
            Snacks.util.set_hl({ PathIgnored = "Normal" }, { prefix = "SnacksPicker" })
        end,
        opts = {
            bigfile = { enabled = false },
            dashboard = {
                enabled = true,
                preset = {
                    header = table.concat({
                        "███╗   ██╗███████╗ ██████╗ ██╗   ██╗██╗███╗   ███╗",
                        "████╗  ██║██╔════╝██╔═══██╗██║   ██║██║████╗ ████║",
                        "██╔██╗ ██║█████╗  ██║   ██║██║   ██║██║██╔████╔██║",
                        "██║╚██╗██║██╔══╝  ██║   ██║╚██╗ ██╔╝██║██║╚██╔╝██║",
                        "██║ ╚████║███████╗╚██████╔╝ ╚████╔╝ ██║██║ ╚═╝ ██║",
                        "╚═╝  ╚═══╝╚══════╝ ╚═════╝   ╚═══╝  ╚═╝╚═╝     ╚═╝",
                    }, "\n"),
                    keys = {
                        { icon = " ", key = "f", desc = "Find file", action = function() Snacks.picker.files() end },
                        { icon = "󰱼 ", key = "g", desc = "Find text", action = function() Snacks.picker.grep() end },
                        { icon = " ", key = "r", desc = "Recent files", action = function() Snacks.picker.recent() end },
                        { icon = "󰙅 ", key = "e", desc = "Explorer", action = function() Snacks.explorer() end },
                        { icon = " ", key = "c", desc = "Configuration", action = function()
                            Snacks.picker.files({ cwd = vim.fn.stdpath("config") })
                        end },
                        { icon = "󰔟 ", key = "s", desc = "Coding stats", action = "<cmd>CodingStats week<cr>" },
                        { icon = "󰒲 ", key = "l", desc = "Plugin manager", action = "<cmd>Lazy<cr>" },
                        { icon = " ", key = "q", desc = "Quit", action = "<cmd>qa<cr>" },
                    },
                },
                sections = {
                    { section = "header" },
                    { section = "keys", gap = 1, padding = 1 },
                    { section = "recent_files", cwd = true, limit = 5, padding = 1 },
                    { section = "startup" },
                },
            },
            explorer = {
                enabled = true,
                replace_netrw = true,
                trash = true,
            },
            image = {
                -- This terminal does not expose a supported graphics protocol.
                -- Keep the image subsystem off instead of probing converters
                -- and renderers on every matching buffer.
                enabled = false,
                doc = { enabled = false },
            },
            indent = {
                enabled = true,
                animate = { enabled = false },
                scope = { enabled = true },
            },
            input = { enabled = true },
            notifier = {
                enabled = true,
                timeout = 3000,
                style = "compact",
            },
            picker = {
                enabled = true,
                ui_select = true,
                layout = {
                    preset = "default",
                },
                sources = {
                    explorer = require("n.plugins.config.explorer"),
                },
            },
            quickfile = { enabled = true },
            scope = { enabled = true, debounce = 100 },
            scroll = { enabled = false },
            statuscolumn = {
                enabled = true,
                left = { "mark", "sign" },
                right = { "fold", "git" },
                folds = { open = false, git_hl = true },
            },
            -- n.core.lsp already highlights references on CursorHold.
            words = { enabled = false },
            styles = {
                notification = {
                    wo = { wrap = true },
                },
            },
        },
        keys = {
            { "<leader><space>", function() Snacks.picker.smart() end, desc = "Smart find" },
            { "<leader>,", function() Snacks.picker.buffers() end, desc = "Buffers" },
            { "<leader>/", function() Snacks.picker.grep() end, desc = "Grep" },
            { "<leader>:", function() Snacks.picker.command_history() end, desc = "Command history" },
            { "<leader>e", function() Snacks.explorer() end, desc = "Explorer" },
            { "<leader>E", function() Snacks.explorer.reveal() end, desc = "Reveal in explorer" },
            { "<leader>ff", function() Snacks.picker.files() end, desc = "Find files" },
            { "<leader>fg", function() Snacks.picker.git_files() end, desc = "Git files" },
            { "<leader>fr", function() Snacks.picker.recent() end, desc = "Recent files" },
            { "<leader>fc", function()
                Snacks.picker.files({ cwd = vim.fn.stdpath("config") })
            end, desc = "Config files" },
            { "<leader>fp", function() Snacks.picker.projects() end, desc = "Projects" },
            { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
            { "<leader>fl", function() Snacks.picker.lines() end, desc = "Buffer lines" },
            { "<leader>fh", function() Snacks.picker.help() end, desc = "Help" },
            { "<leader>fk", function() Snacks.picker.keymaps() end, desc = "Keymaps" },
            { "<leader>fn", function() Snacks.picker.notifications() end, desc = "Notifications" },
            { "<leader>gb", function() Snacks.picker.git_branches() end, desc = "Git branches" },
            { "<leader>gl", function() Snacks.picker.git_log() end, desc = "Git log" },
            { "<leader>gs", function() Snacks.picker.git_status() end, desc = "Git status" },
            { "<leader>bd", function() Snacks.bufdelete() end, desc = "Delete buffer" },
            { "<leader>bo", function() Snacks.bufdelete.other() end, desc = "Delete other buffers" },
            { "<leader>.", function() Snacks.scratch() end, desc = "Scratch buffer" },
            { "<leader>z", function() Snacks.zen() end, desc = "Zen mode" },
            { "<leader>tt", function() Snacks.terminal() end, desc = "Terminal" },
        },
        init = function()
            _G.dd = function(...)
                Snacks.debug.inspect(...)
            end
            _G.bt = function()
                Snacks.debug.backtrace()
            end
        end,
    },

    {
        "folke/noice.nvim",
        event = "VeryLazy",
        dependencies = {
            "MunifTanjim/nui.nvim",
        },
        opts = {
            notify = { enabled = false },
            lsp = {
                progress = { enabled = false },
                override = {
                    ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
                    ["vim.lsp.util.stylize_markdown"] = true,
                },
            },
            presets = {
                bottom_search = true,
                command_palette = true,
                long_message_to_split = true,
                lsp_doc_border = true,
            },
            routes = {
                {
                    filter = {
                        event = "msg_show",
                        any = {
                            { find = "%d+L, %d+B" },
                            { find = "; after #%d+" },
                            { find = "; before #%d+" },
                        },
                    },
                    view = "mini",
                },
            },
        },
        keys = {
            { "<leader>nl", "<cmd>Noice last<cr>", desc = "Last message" },
            { "<leader>nh", "<cmd>Noice history<cr>", desc = "Message history" },
            { "<leader>nd", "<cmd>Noice dismiss<cr>", desc = "Dismiss messages" },
        },
    },

    {
        "nvim-lualine/lualine.nvim",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = function()
            local function lsp_clients()
                local names = {}
                for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
                    names[#names + 1] = client.name
                end
                return #names > 0 and "  " .. table.concat(names, ", ") or ""
            end

            return {
                options = {
                    theme = "tokyonight",
                    globalstatus = true,
                    disabled_filetypes = {
                        statusline = { "dashboard" },
                    },
                    component_separators = { left = "│", right = "│" },
                    section_separators = { left = "", right = "" },
                    refresh = { statusline = 500, tabline = 1000, winbar = 1000 },
                },
                sections = {
                    lualine_a = { { "mode", separator = { left = "", right = "" } } },
                    lualine_b = { "branch", "diff" },
                    lualine_c = {
                        { "filename", path = 1, symbols = { modified = " ●", readonly = " " } },
                    },
                    lualine_x = {
                        { "diagnostics", sources = { "nvim_diagnostic" } },
                        lsp_clients,
                        "filetype",
                    },
                    lualine_y = { "progress" },
                    lualine_z = { { "location", separator = { left = "", right = "" } } },
                },
                extensions = { "lazy", "mason", "quickfix", "trouble" },
            }
        end,
    },

    {
        "akinsho/bufferline.nvim",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            { "<leader>bp", "<cmd>BufferLinePick<cr>", desc = "Pick buffer" },
            { "<leader>bP", "<cmd>BufferLineTogglePin<cr>", desc = "Pin buffer" },
            { "<leader>bl", "<cmd>BufferLineCloseRight<cr>", desc = "Close buffers right" },
            { "<leader>bh", "<cmd>BufferLineCloseLeft<cr>", desc = "Close buffers left" },
        },
        opts = {
            options = {
                mode = "buffers",
                diagnostics = "nvim_lsp",
                diagnostics_update_in_insert = false,
                always_show_bufferline = false,
                separator_style = "slant",
                indicator = { style = "underline" },
                modified_icon = "●",
                close_icon = "",
                left_trunc_marker = "",
                right_trunc_marker = "",
                show_close_icon = false,
                hover = {
                    enabled = true,
                    delay = 200,
                    reveal = { "close" },
                },
            },
        },
        config = function(_, opts)
            require("bufferline").setup(opts)
            require("n.core.buffer_limit").setup()
        end,
    },

    {
        "folke/which-key.nvim",
        event = "VeryLazy",
        keys = {
            {
                "<leader>?",
                function()
                    require("which-key").show({ global = false })
                end,
                desc = "Buffer keymaps",
            },
        },
        opts = {
            preset = "modern",
            triggers = {},
            expand = 1,
            notify = false,
            win = {
                border = "rounded",
                padding = { 1, 2 },
                title = true,
                title_pos = "center",
            },
            icons = {
                breadcrumb = "»",
                separator = "➜",
                group = "+",
            },
            spec = {
                { "<leader>b", group = "Buffers", icon = "󰓩" },
                { "<leader>c", group = "Code", icon = "" },
                { "<leader>f", group = "Find", icon = "" },
                { "<leader>g", group = "Git", icon = "󰊢" },
                { "<leader>n", group = "Notifications", icon = "󰂚" },
                { "<leader>p", group = "Project", icon = "" },
                { "<leader>s", group = "Search/Session", icon = "󰛔" },
                { "<leader>t", group = "Terminal/Toggle", icon = "" },
                { "<leader>x", group = "Diagnostics", icon = "󰒡" },
            },
        },
    },

    {
        "nvim-tree/nvim-web-devicons",
        lazy = true,
        opts = { default = true },
    },
}
