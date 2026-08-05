require("blink.cmp").setup({
    keymap = {
        preset = "super-tab",
    },
    completion = {
        menu = {
            draw = {
                columns = {
                    { "kind_icon" },
                    { "label", "label_description", gap = 1 },
                    { "kind" },
                },
            },
        },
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
    signature = {
        enabled = true,
    },
})
