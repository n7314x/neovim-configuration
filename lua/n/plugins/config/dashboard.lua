local alpha = require("alpha")
local dashboard = require("alpha.themes.dashboard")

dashboard.section.header.val = {
    [[  ██╗  ██╗███████╗██╗     ██╗     ███████╗         ]],
    [[  ██║  ██║██╔════╝██║     ██║     ██╔════╝         ]],
    [[  ███████║█████╗  ██║     ██║     ███████╗         ]],
    [[  ██╔══██║██╔══╝  ██║     ██║     ╚════██║         ]],
    [[  ██║  ██║███████╗███████╗███████╗███████║         ]],
    [[  ╚═╝  ╚═╝╚══════╝╚══════╝╚══════╝╚══════╝         ]],
    [[                                                    ]],
    [[               ── H E L L S Q U I E T ──           ]],
}

dashboard.section.header.opts.hl = "AlphaHeader"

dashboard.section.buttons.val = {
    dashboard.button("n", "  New file", ":ene <BAR> startinsert<CR>"),
    dashboard.button("f", "  Find file", ":lua Snacks.picker.files()<CR>"),
    dashboard.button("g", "󰱼  Find text", ":lua Snacks.picker.grep()<CR>"),
    dashboard.button("r", "  Recent files", ":lua Snacks.picker.recent()<CR>"),
    dashboard.button("e", "󰙅  File explorer", ":Neotree float filesystem reveal<CR>"),
    dashboard.button("p", "  New C++ project", ":ProjectStart<CR>"),
    dashboard.button("s", "󰔟  Coding stats", ":CodingStats week<CR>"),
    dashboard.button(
        "c",
        "  Neovim config",
        ":cd ~/.config/nvim <BAR> Neotree float filesystem reveal<CR>"
    ),
    dashboard.button("q", "󰅚  Quit Neovim", ":qa<CR>"),
}

dashboard.section.buttons.opts.hl = "AlphaButtons"
dashboard.section.buttons.opts.hl_shortcut = "AlphaShortcut"

local compact = vim.o.lines < 34
dashboard.section.buttons.opts.spacing = compact and 0 or 1

local version = vim.version()
local plugin_count = vim.tbl_count(_G.packer_plugins or {})

dashboard.section.footer.val = string.format(
    "  v%d.%d.%d   •     %d plugins   •   %s",
    version.major,
    version.minor,
    version.patch,
    plugin_count,
    vim.o.columns >= 80 and os.date("%A, %B %d") or os.date("%b %d")
)
dashboard.section.footer.opts.hl = "AlphaFooter"

dashboard.config.layout = {
    { type = "padding", val = compact and 1 or 2 },
    dashboard.section.header,
    { type = "padding", val = compact and 0 or 1 },
    dashboard.section.buttons,
    { type = "padding", val = compact and 0 or 1 },
    dashboard.section.footer,
}

dashboard.config.opts.noautocmd = true

alpha.setup(dashboard.config)
