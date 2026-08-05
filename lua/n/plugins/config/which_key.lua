local which_key = require("which-key")

which_key.setup({
    preset = "modern",
    delay = 250,
    expand = 1,
    notify = false,
    win = {
        border = "rounded",
        padding = {
            1,
            2,
        },
        title = true,
        title_pos = "center",
    },
    layout = {
        width = {
            min = 20,
            max = 50,
        },
        spacing = 3,
    },
    icons = {
        breadcrumb = "»",
        separator = "➜",
        group = "+",
    },
})

which_key.add({
    { "<leader>b", group = "Buffers", icon = "󰓩" },
    { "<leader>e", desc = "File explorer", icon = "󰙅" },
    { "<leader>f", desc = "Floating file explorer", icon = "󰙅" },
    { "<leader>n", group = "Notifications", icon = "󰂚" },
    { "<leader>p", group = "Pick", icon = "" },
    { "<leader>u", desc = "Undo history", icon = "󰕌" },
})
