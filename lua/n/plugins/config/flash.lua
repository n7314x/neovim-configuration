local flash = require("flash")

flash.setup({})

local function set_flash_label_highlight()
    vim.api.nvim_set_hl(0, "FlashLabel", {
        bg = "#ffff00",
        fg = "#000000",
        bold = true,
    })
end

set_flash_label_highlight()

vim.api.nvim_create_autocmd("ColorScheme", {
    callback = set_flash_label_highlight,
    desc = "Keep Flash labels bright and readable",
})

vim.keymap.set({ "n", "x", "o" }, "s", function()
    flash.jump()
end, { desc = "Flash" })

vim.keymap.set({ "n", "x", "o" }, "S", function()
    flash.treesitter()
end, { desc = "Flash Treesitter" })

vim.keymap.set("o", "r", function()
    flash.remote()
end, { desc = "Remote Flash" })

vim.keymap.set({ "o", "x" }, "R", function()
    flash.treesitter_search()
end, { desc = "Treesitter Search" })

vim.keymap.set("c", "<C-s>", function()
    flash.toggle()
end, { desc = "Toggle Flash Search" })
