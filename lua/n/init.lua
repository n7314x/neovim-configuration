vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.g.mapleader = " "
vim.g.maplocalleader = " "

if vim.env.NVIM_LATEX_MODE == "1" then
    vim.g.latex_mode = true
end

require("n.core.options")
require("n.core.large_file").setup()
require("n.core.autocmds")
require("n.core.keymaps")
require("n.core.lazy")
require("n.tools.copyplus")
require("n.tools.projectstart")
vim.api.nvim_create_user_command("Wp", function()
    require("n.tools.write_pretty").run()
end, { desc = "Save and format project source files with 4 spaces" })

if vim.g.latex_mode then
    require("n.latex").setup()
end
