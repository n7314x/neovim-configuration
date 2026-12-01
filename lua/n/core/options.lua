local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.cursorline = true
opt.cursorlineopt = "number"
opt.signcolumn = "yes"
opt.colorcolumn = "80"

opt.tabstop = 4
opt.softtabstop = 4
opt.shiftwidth = 4
opt.expandtab = false
opt.smartindent = true
opt.breakindent = true
opt.wrap = false

opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true
opt.hlsearch = false
opt.inccommand = "split"

opt.swapfile = false
opt.backup = false
opt.writebackup = false
opt.undofile = true
opt.undolevels = 10000

opt.termguicolors = true
opt.mouse = "a"
opt.mousemoveevent = true
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.smoothscroll = true

opt.splitbelow = true
opt.splitright = true
opt.splitkeep = "screen"
opt.equalalways = false

opt.updatetime = 500
opt.timeoutlen = 400
opt.ttimeoutlen = 10

opt.completeopt = { "menu", "menuone", "noselect" }
opt.pumheight = 12
opt.pumblend = 0
opt.winblend = 0
opt.winborder = "rounded"

opt.showmode = false
opt.laststatus = 3
opt.showtabline = 2
opt.cmdheight = 0
opt.ruler = false
opt.showcmd = false
opt.confirm = true
opt.virtualedit = "block"
opt.jumpoptions = "view"
opt.isfname:append("@-@")
opt.shortmess:append({ I = true, c = true })

opt.list = true
opt.listchars = {
    tab = "» ",
    trail = "·",
    nbsp = "␣",
    extends = "›",
    precedes = "‹",
}

opt.fillchars = {
    eob = " ",
    fold = " ",
    foldopen = "",
    foldclose = "",
    foldsep = " ",
    diff = "╱",
    vert = "│",
}

opt.foldlevel = 99
opt.foldlevelstart = 99
opt.foldenable = true
opt.foldmethod = "manual"

opt.sessionoptions = {
    "buffers",
    "curdir",
    "tabpages",
    "winsize",
    "help",
    "globals",
    "skiprtp",
    "folds",
}

opt.guicursor = {
    "n-v-c:block",
    "i-ci-ve:ver25",
    "r-cr:hor20",
    "o:hor50",
}

vim.filetype.add({
    extension = {
        mdx = "markdown.mdx",
    },
})
