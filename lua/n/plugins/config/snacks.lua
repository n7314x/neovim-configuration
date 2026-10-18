require("snacks").setup({
    image = {
        -- Render raster image files as images when they are opened. SVG is
        -- intentionally omitted so it remains editable as text.
        formats = {
            "png",
            "apng",
            "jpg",
            "jpeg",
            "jpe",
            "jfif",
            "gif",
            "bmp",
            "webp",
            "tif",
            "tiff",
            "heic",
            "heif",
            "avif",
            "ico",
            "cur",
            "jp2",
            "j2k",
            "pbm",
            "pgm",
            "ppm",
            "pnm",
            "pam",
            "exr",
            "hdr",
            "dds",
            "tga",
            "pcx",
            "psd",
            "xbm",
            "xpm",
        },
        doc = {
            enabled = false,
        },
    },
    indent = {
        enabled = false,
    },
    input = {
        enabled = true,
    },
    notifier = {
        enabled = false,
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

require("n.plugins.config.statuscolumn").setup()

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
