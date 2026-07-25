vim.keymap.set(
    "n",
    "<leader>pv",
    "<cmd>Neotree toggle filesystem reveal left<CR>",
    {
        silent = true,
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
vim.keymap.set("x", "<leader>p", [["_dP]])

-- next greatest remap ever : asbjornHaland
vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]])
vim.keymap.set("n", "<leader>Y", [["+Y]])

vim.keymap.set({ "n", "v" }, "<leader>d", "\"_d")

vim.keymap.set("i", "<C-c>", "<Esc>")

vim.keymap.set("n", "Q", "<nop>")

vim.keymap.set("n", "<C-k>", "<cmd>cnext<CR>zz")
vim.keymap.set("n", "<C-j>", "<cmd>cprev<CR>zz")
vim.keymap.set("n", "<leader>k", "<cmd>lnext<CR>zz")
vim.keymap.set("n", "<leader>j", "<cmd>lprev<CR>zz")

vim.keymap.set("n", "<leader>s", [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]])

vim.keymap.set(
    "n",
    "<leader>ee",
    "oif err != nil {<CR>}<Esc>Oreturn err<Esc>"
)

vim.keymap.set(
    "n",
    "<leader>ea",
    "oassert.NoError(err, \"\")<Esc>F\";a"
)

vim.keymap.set(
    "n",
    "<leader>ef",
    "oif err != nil {<CR>}<Esc>Olog.Fatalf(\"error: %s\\n\", err.Error())<Esc>jj"
)

vim.keymap.set(
    "n",
    "<leader>el",
    "oif err != nil {<CR>}<Esc>O.logger.Error(\"error\", \"error\", err)<Esc>F.;i"
)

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

-- this stops macros from recording after pressing q and requires you to leader then press q
vim.keymap.set("n", "q", "<Nop>", { silent = true })
vim.keymap.set("n", "<leader>q", "q")

-- write to a file by pressing leaader then w instead of just doing :w
vim.keymap.set("n", "<leader>w", "<cmd>w<CR>", { noremap = true, silent = true })
-- does the same thing as above except in insert mode
vim.keymap.set("i", "<leader>w", "<Esc><cmd>w<CR>a", { noremap = true, silent = true })

-- this lets you press leader and then x to write then exit
vim.keymap.set("n", "<leader>x", "<cmd>wq<CR>", { silent = true })
