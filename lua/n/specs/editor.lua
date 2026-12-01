return {
    {
        "nvim-treesitter/nvim-treesitter",
        branch = "main",
        lazy = false,
        build = ":TSUpdate",
        config = function(plugin)
            -- Use the queries shipped with this checkout even when the install
            -- directory still has query symlinks from the old plugin manager.
            vim.opt.rtp:append(plugin.dir .. "/runtime")
            require("n.plugins.config.treesitter_main")
        end,
    },

    {
        "nvim-treesitter/nvim-treesitter-context",
        event = { "BufReadPost", "BufNewFile" },
        dependencies = { "nvim-treesitter/nvim-treesitter" },
        opts = {
            enable = true,
            max_lines = 3,
            min_window_height = 20,
            multiline_threshold = 10,
            trim_scope = "outer",
            mode = "cursor",
            separator = "─",
            on_attach = function(bufnr)
                return not vim.b[bufnr].large_file
            end,
        },
        keys = {
            { "<leader>tc", "<cmd>TSContext toggle<cr>", desc = "Toggle code context" },
        },
    },

    {
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        config = function()
            require("n.plugins.config.autopairs")
        end,
    },

    {
        "folke/flash.nvim",
        lazy = false,
        config = function()
            require("n.plugins.config.flash")
        end,
    },

    {
        "lewis6991/gitsigns.nvim",
        event = { "BufReadPre", "BufNewFile" },
        config = function()
            require("n.plugins.config.gitsigns")
        end,
    },

    {
        "folke/trouble.nvim",
        cmd = "Trouble",
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {
            focus = true,
            auto_close = true,
            warn_no_results = false,
            open_no_results = true,
        },
        keys = {
            { "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", desc = "Workspace diagnostics" },
            { "<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", desc = "Buffer diagnostics" },
            { "<leader>xs", "<cmd>Trouble symbols toggle focus=false<cr>", desc = "Document symbols" },
            { "<leader>xl", "<cmd>Trouble lsp toggle focus=false win.position=right<cr>", desc = "LSP locations" },
            { "<leader>xq", "<cmd>Trouble qflist toggle<cr>", desc = "Quickfix list" },
            { "<leader>xL", "<cmd>Trouble loclist toggle<cr>", desc = "Location list" },
        },
    },

    {
        "folke/todo-comments.nvim",
        event = { "BufReadPost", "BufNewFile" },
        dependencies = { "nvim-lua/plenary.nvim" },
        opts = {
            signs = true,
            highlight = {
                multiline = false,
                keyword = "wide",
                after = "fg",
            },
        },
        keys = {
            { "]t", function() require("todo-comments").jump_next() end, desc = "Next TODO" },
            { "[t", function() require("todo-comments").jump_prev() end, desc = "Previous TODO" },
            { "<leader>xt", "<cmd>Trouble todo toggle<cr>", desc = "TODO list" },
            {
                "<leader>ft",
                function()
                    Snacks.picker.todo_comments()
                end,
                desc = "Find TODOs",
            },
        },
    },

    {
        "folke/persistence.nvim",
        event = "BufReadPre",
        opts = {
            dir = vim.fn.stdpath("state") .. "/sessions/",
            need = 1,
            branch = true,
        },
        keys = {
            { "<leader>ss", function() require("persistence").load() end, desc = "Restore session" },
            { "<leader>sS", function() require("persistence").select() end, desc = "Select session" },
            { "<leader>sl", function() require("persistence").load({ last = true }) end, desc = "Restore last session" },
            { "<leader>sd", function() require("persistence").stop() end, desc = "Do not save session" },
        },
    },

    {
        "echasnovski/mini.indentscope",
        -- Snacks already draws indent guides and the current scope.
        enabled = false,
        event = "VeryLazy",
        opts = {
            symbol = "│",
            options = { try_as_border = true },
            draw = { animation = function() return 0 end },
        },
        init = function()
            vim.api.nvim_create_autocmd("FileType", {
                pattern = {
                    "dashboard",
                    "help",
                    "lazy",
                    "mason",
                    "noice",
                    "snacks_dashboard",
                    "snacks_picker_input",
                    "snacks_picker_list",
                    "terminal",
                },
                callback = function(event)
                    vim.b[event.buf].miniindentscope_disable = true
                end,
            })
        end,
    },

    {
        "mbbill/undotree",
        cmd = "UndotreeToggle",
        keys = {
            { "<leader>u", "<cmd>UndotreeToggle<cr>", desc = "Undo history" },
        },
        init = function()
            vim.g.undotree_WindowLayout = 2
            vim.g.undotree_SplitWidth = 35
            vim.g.undotree_SetFocusWhenToggle = 1
        end,
    },
}
