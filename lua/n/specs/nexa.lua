return {
    {
        dir = vim.fn.stdpath("config") .. "/nexa.nvim",
        name = "nexa.nvim",
        lazy = false,
        main = "nexa",
        opts = {},
        -- No Nexa parser/query is installed. Keep the bundled Vim syntax;
        -- do not substitute a TypeScript/TSX parser for the Nexa language.
    },
}
