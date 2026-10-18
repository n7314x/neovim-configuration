local treesitter = require("nvim-treesitter")

treesitter.setup({ install_dir = vim.fn.stdpath("data") .. "/site" })

local languages = {
    "css",
    "html",
    "javascript",
    "jsdoc",
    "json",
    "tsx",
    "typescript",
}

if vim.fn.executable("tree-sitter") == 1 then
    treesitter.install(languages)
end

vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("n_treesitter", { clear = true }),
    pattern = {
        "css",
        "html",
        "javascript",
        "javascriptreact",
        "json",
        "typescript",
        "typescriptreact",
    },
    callback = function(event)
        if pcall(vim.treesitter.start, event.buf) and event.match ~= "typescript"
            and event.match ~= "typescriptreact"
        then
            vim.bo[event.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
    end,
})
