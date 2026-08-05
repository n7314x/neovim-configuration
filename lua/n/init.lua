vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.g.mapleader = " "
vim.g.maplocalleader = " "

require("n.core.options")
require("n.core.keymaps")
require("n.plugins")
require("n.tools.copyplus")
require("n.tools.projectstart")
