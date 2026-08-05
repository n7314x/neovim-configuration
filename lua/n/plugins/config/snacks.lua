require("snacks").setup({
    indent = {
        enabled = false,
    },
    input = {
        enabled = true,
    },
    notifier = {
        enabled = true,
        timeout = 3000,
        style = "compact",
        top_down = true,
    },
    picker = {
        enabled = true,
        ui_select = true,
    },
    statuscolumn = {
        enabled = true,
        folds = {
            open = false,
            git_hl = true,
        },
    },
})

local map = vim.keymap.set

map("n", "<leader>pp", function()
    Snacks.picker.smart()
end, { desc = "Smart picker" })

map("n", "<leader>pf", function()
    Snacks.picker.files()
end, { desc = "Find files" })

map("n", "<leader>pg", function()
    Snacks.picker.grep()
end, { desc = "Find text" })

map("n", "<leader>pb", function()
    Snacks.picker.buffers()
end, { desc = "Find buffers" })

map("n", "<leader>pr", function()
    Snacks.picker.recent()
end, { desc = "Recent files" })

map("n", "<leader>ph", function()
    Snacks.picker.help()
end, { desc = "Help tags" })

map("n", "<leader>pk", function()
    Snacks.picker.keymaps()
end, { desc = "Search keymaps" })

map("n", "<leader>nh", function()
    Snacks.notifier.show_history()
end, { desc = "Notification history" })
