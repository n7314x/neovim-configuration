local alpha = require("alpha")
local dashboard = require("alpha.themes.dashboard")

dashboard.section.header.val = {
    [[ ██╗  ██╗███████╗██╗     ██╗     ███████╗]],
    [[ ██║  ██║██╔════╝██║     ██║     ██╔════╝]],
    [[ ███████║█████╗  ██║     ██║     ███████╗]],
    [[ ██╔══██║██╔══╝  ██║     ██║     ╚════██║]],
    [[ ██║  ██║███████╗███████╗███████╗███████║]],
    [[ ╚═╝  ╚═╝╚══════╝╚══════╝╚══════╝╚══════╝]],
    [[                                             ]],
    [[              H E L L S Q U I E T            ]],
}

dashboard.section.buttons.val = {
    dashboard.button("e", "  New file", ":ene <BAR> startinsert<CR>"),
    dashboard.button("f", "󰱼  Find file", ":Telescope find_files<CR>"),
    dashboard.button("r", "  Recent files", ":Telescope oldfiles<CR>"),
    dashboard.button("g", "󰊢  Search text", ":Telescope live_grep<CR>"),
    dashboard.button("c", "  Neovim config", ":cd ~/.config/nvim | Telescope find_files<CR>"),
    dashboard.button("q", "󰅚  Quit Neovim", ":qa<CR>"),
}

dashboard.section.footer.val = {
    "Code carefully. Build intentionally.",
}

dashboard.config.opts.noautocmd = true

alpha.setup(dashboard.config)
