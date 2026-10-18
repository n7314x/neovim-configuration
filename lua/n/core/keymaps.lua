vim.keymap.set(
    "n",
    "<leader>pv",
    "<cmd>Neotree toggle filesystem reveal left<CR>",
    {
        silent = true,
        desc = "Reveal file in explorer",
    }
)

-- truly the best remap ive ever discovered; lets you press the keys below to exit insert mode
vim.keymap.set("i", "jk", "<Esc>", { silent = true })
vim.keymap.set("i", "JK", "<Esc>", { silent = true })
vim.keymap.set("i", "kj", "<Esc>", { silent = true })
vim.keymap.set("i", "KJ", "<Esc>", { silent = true })


vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv")
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv")

vim.keymap.set("n", "J", "mzJ`z")
vim.keymap.set("n", "<C-d>", "<C-d>zz")
vim.keymap.set("n", "<C-u>", "<C-u>zz")
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")
vim.keymap.set("n", "=ap", "ma=ap'a")

-- greatest remap ever (according to mr primeagen)
vim.keymap.set("x", "<leader>p", [["_dP]], { desc = "Paste without replacing register" })

-- next greatest remap ever : asbjornHaland
vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]], { desc = "Yank to system clipboard" })
vim.keymap.set("n", "<leader>Y", [["+Y]], { desc = "Yank line to system clipboard" })

vim.keymap.set({ "n", "v" }, "<leader>d", "\"_d", { desc = "Delete without replacing register" })

vim.keymap.set("i", "<C-c>", "<Esc>")

vim.keymap.set("n", "Q", "<nop>")

vim.keymap.set("n", "<C-k>", "<cmd>cnext<CR>zz")
vim.keymap.set("n", "<C-j>", "<cmd>cprev<CR>zz")
vim.keymap.set("n", "<leader>k", "<cmd>lnext<CR>zz", { desc = "Next location-list item" })
vim.keymap.set("n", "<leader>j", "<cmd>lprev<CR>zz", { desc = "Previous location-list item" })

vim.keymap.set("n", "<leader>cd", function()
    vim.diagnostic.open_float({ scope = "line" })
end, { desc = "Show line diagnostics" })

vim.keymap.set("n", "[d", function()
    vim.diagnostic.jump({ count = -1, float = true })
end, { desc = "Previous diagnostic" })

vim.keymap.set("n", "]d", function()
    vim.diagnostic.jump({ count = 1, float = true })
end, { desc = "Next diagnostic" })

vim.keymap.set("n", "<leader>s", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]], {
    desc = "Replace word under cursor",
})

-- opens the neotree sidebar filesystem
vim.keymap.set(
    "n",
    "<leader>e",
    "<cmd>Neotree toggle filesystem reveal left<CR>",
    {
        silent = true,
        desc = "Toggle file explorer",
    }
)

-- opens the neotree floating filesystem
vim.keymap.set(
    "n",
    "<leader>f",
    "<cmd>Neotree float filesystem reveal<CR>",
    {
        silent = true,
        desc = "Floating file explorer",
    }
)

-- Browser-safe window navigation (avoids Ctrl-W, which closes browser tabs).
local function focus_file_explorer()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].filetype == "neo-tree" then
            vim.api.nvim_set_current_win(win)
            return
        end
    end

    vim.cmd("Neotree focus filesystem left")
end

vim.keymap.set("n", "<leader>h", focus_file_explorer, {
    silent = true,
    desc = "Focus file explorer",
})

vim.keymap.set("n", "<leader>l", "<cmd>wincmd l<CR>", {
    silent = true,
    desc = "Focus window to the right",
})

-- this stops macros from recording after pressing q and requires you to leader then press q
vim.keymap.set("n", "q", "<Nop>", { silent = true })
vim.keymap.set("n", "<leader>q", "q", { desc = "Record macro" })

-- Make exact :q and :w commands act on all windows and buffers.
-- Neovim requires user commands to start with a capital letter, so map
-- the typed :wp command to :Wp when Enter is pressed.
vim.keymap.set("c", "<CR>", function()
    if vim.fn.getcmdtype() == ":" then
        local command = vim.fn.getcmdline()
        if command == "wp" then
            return "<C-u>Wp<CR>"
        end
        if command == "q" or command == "w" then
            return "a<CR>"
        end
    end
    return "<CR>"
end, { expr = true })

-- write to a file by pressing leader then w instead of just doing :w
vim.keymap.set("n", "<leader>w", "<cmd>w<CR>", {
    noremap = true,
    silent = true,
    desc = "Write file",
})

-- this lets you press leader and then x to write then exit
vim.keymap.set("n", "<leader>x", "<cmd>wq<CR>", { silent = true, desc = "Write and quit" })
