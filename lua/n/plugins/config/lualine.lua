require("lualine").setup({
    options = {
        theme = "auto",
        globalstatus = true,
        component_separators = {
            left = "│",
            right = "│",
        },
        section_separators = {
            left = "",
            right = "",
        },
        disabled_filetypes = {
            statusline = {
                "alpha",
            },
        },
    },
    sections = {
        lualine_a = {
            {
                "mode",
                fmt = function(mode)
                    return mode
                end,
            },
        },
        lualine_b = {
            "branch",
            "diff",
        },
        lualine_c = {
            {
                "filename",
                path = 1,
                symbols = {
                    modified = " ●",
                    readonly = " ",
                    unnamed = "Untitled",
                },
            },
        },
        lualine_x = {
            "diagnostics",
            "encoding",
            "filetype",
        },
        lualine_y = {
            "progress",
        },
        lualine_z = {
            "location",
        },
    },
})
