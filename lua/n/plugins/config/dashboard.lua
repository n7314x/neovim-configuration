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
    dashboard.button("f", "󰱼  Browse files", ":Neotree float filesystem reveal<CR>"),
    dashboard.button(
        "c",
        "  Neovim config",
        ":cd ~/.config/nvim <BAR> Neotree float filesystem reveal<CR>"
    ),
    dashboard.button("q", "󰅚  Quit Neovim", ":qa<CR>"),
}

dashboard.section.footer.val = {
    "Code carefully. Build intentionally.",
}

dashboard.config.opts.noautocmd = true

alpha.setup(dashboard.config)
