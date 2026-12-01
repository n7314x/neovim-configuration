local map = vim.keymap.set

map("i", "jk", "<Esc>", { silent = true })
map("i", "JK", "<Esc>", { silent = true })
map("i", "kj", "<Esc>", { silent = true })
map("i", "KJ", "<Esc>", { silent = true })
map("i", "<C-c>", "<Esc>")

map("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
map("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })

map("n", "J", "mzJ`z")
map("n", "<C-d>", "<C-d>zz")
map("n", "<C-u>", "<C-u>zz")
map("n", "n", "nzzzv")
map("n", "N", "Nzzzv")
map("n", "=ap", "ma=ap'a", { desc = "Format paragraph" })

map("x", "<leader>p", [["_dP]], { desc = "Paste without replacing register" })
map("n", "<leader>y", [["+y]], { desc = "Yank to system clipboard" })
map("x", "<leader>y", [["+ygv]], { desc = "Yank to system clipboard and keep selection" })
map("n", "<leader>Y", [["+Y]], { desc = "Yank line to system clipboard" })
map({ "n", "v" }, "<leader>d", [["_d]], { desc = "Delete without replacing register" })

map("n", "Q", "<Nop>")
map("n", "q", "<Nop>", { silent = true })
map("n", "<leader>q", "q", { desc = "Record macro" })

map("n", "<leader>w", "<cmd>write<cr>", { silent = true, desc = "Write file" })
map("n", "<leader>x", "<cmd>wqall<cr>", { silent = true, desc = "Save all and quit" })
map("n", "<leader>Q", "<cmd>qa<cr>", { silent = true, desc = "Quit all" })

map("n", "<leader>h", "<cmd>wincmd h<cr>", { silent = true, desc = "Window left" })
map("n", "<leader>j", "<cmd>wincmd j<cr>", { silent = true, desc = "Window down" })
map("n", "<leader>k", "<cmd>wincmd k<cr>", { silent = true, desc = "Window up" })
map("n", "<leader>l", "<cmd>wincmd l<cr>", { silent = true, desc = "Window right" })

map("n", "<C-k>", "<cmd>cnext<cr>zz", { desc = "Next quickfix item" })
map("n", "<C-j>", "<cmd>cprev<cr>zz", { desc = "Previous quickfix item" })

map("n", "<leader>cd", function()
    vim.diagnostic.open_float({ scope = "line" })
end, { desc = "Line diagnostics" })
map("n", "[d", function()
    vim.diagnostic.jump({ count = -1, float = true })
end, { desc = "Previous diagnostic" })
map("n", "]d", function()
    vim.diagnostic.jump({ count = 1, float = true })
end, { desc = "Next diagnostic" })

map("n", "<leader>s", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]], {
    desc = "Replace word under cursor",
})

map("n", "[b", "<cmd>bprevious<cr>", { silent = true, desc = "Previous buffer" })
map("n", "]b", "<cmd>bnext<cr>", { silent = true, desc = "Next buffer" })

map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Enter normal mode" })

-- Preserve the existing command-line shortcuts: :wp runs the project writer,
-- while exact :w and :q apply to every open buffer/window.
map("c", "<CR>", function()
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
