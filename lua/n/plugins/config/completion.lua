require("blink.cmp").setup({
    keymap = {
        preset = "super-tab",
    },
    completion = {
        documentation = {
            auto_show = true,
            auto_show_delay_ms = 300,
        },
    },
    sources = {
        default = {
            "lsp",
            "path",
            "snippets",
            "buffer",
        },
    },
    fuzzy = {
        implementation = "prefer_rust_with_warning",
    },
})
