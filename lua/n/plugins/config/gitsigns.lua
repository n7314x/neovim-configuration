local gitsigns = require("gitsigns")

gitsigns.setup({
    update_debounce = 300,
    max_file_length = require("n.core.large_file").limits.lines,
    signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        changedelete = { text = "▎" },
        untracked = { text = "▎" },
    },
    signs_staged = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        changedelete = { text = "▎" },
    },
    current_line_blame = false,
    current_line_blame_opts = {
        delay = 350,
        virt_text_pos = "eol",
    },
    preview_config = {
        border = "rounded",
        style = "minimal",
        relative = "cursor",
        row = 0,
        col = 1,
    },
    on_attach = function(bufnr)
        if vim.b[bufnr].large_file then
            return false
        end
        local function map(mode, lhs, rhs, desc)
            vim.keymap.set(mode, lhs, rhs, {
                buffer = bufnr,
                silent = true,
                desc = desc,
            })
        end

        map("n", "]h", function()
            if vim.wo.diff then
                vim.cmd.normal({ "]c", bang = true })
            else
                gitsigns.nav_hunk("next")
            end
        end, "Next git hunk")
        map("n", "[h", function()
            if vim.wo.diff then
                vim.cmd.normal({ "[c", bang = true })
            else
                gitsigns.nav_hunk("prev")
            end
        end, "Previous git hunk")
        map("n", "<leader>ghs", gitsigns.stage_hunk, "Stage hunk")
        map("n", "<leader>ghr", gitsigns.reset_hunk, "Reset hunk")
        map("v", "<leader>ghs", function()
            gitsigns.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
        end, "Stage selected hunk")
        map("v", "<leader>ghr", function()
            gitsigns.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
        end, "Reset selected hunk")
        map("n", "<leader>ghS", gitsigns.stage_buffer, "Stage buffer")
        map("n", "<leader>ghu", gitsigns.undo_stage_hunk, "Undo stage hunk")
        map("n", "<leader>ghp", gitsigns.preview_hunk, "Preview hunk")
        map("n", "<leader>ghb", function()
            gitsigns.blame_line({ full = true })
        end, "Blame line")
        map("n", "<leader>ghd", gitsigns.diffthis, "Diff against index")
        map("n", "<leader>gtb", gitsigns.toggle_current_line_blame, "Toggle line blame")
        map("n", "<leader>gtd", gitsigns.toggle_deleted, "Toggle deleted lines")
        map({ "o", "x" }, "ih", gitsigns.select_hunk, "Select git hunk")
    end,
})
