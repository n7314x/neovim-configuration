local treesitter = require("nvim-treesitter")

treesitter.setup({
    install_dir = vim.fn.stdpath("data") .. "/site",
})

local languages = {
    "bash",
    "c",
    "cpp",
    "css",
    "html",
    "javascript",
    "jsdoc",
    "json",
    "lua",
    "markdown",
    "markdown_inline",
    "python",
    "query",
    "regex",
    "tsx",
    "typescript",
    "vim",
    "vimdoc",
}

vim.treesitter.language.register("json", "jsonc")
vim.treesitter.language.register("markdown", "markdown.mdx")

local filetypes = {
    "bash",
    "c",
    "cpp",
    "css",
    "html",
    "javascript",
    "javascriptreact",
    "json",
    "jsonc",
    "lua",
    "markdown",
    "markdown.mdx",
    "python",
    "typescript",
    "typescriptreact",
    "vim",
}

local function start_highlighting(bufnr, filetype)
    if vim.b[bufnr].large_file then
        return
    end

    if pcall(vim.treesitter.start, bufnr)
        and filetype ~= "typescript"
        and filetype ~= "typescriptreact"
        and filetype ~= "cpp"
    then
        vim.bo[bufnr].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
end

local priority_languages = { "tsx", "typescript" }

local function retry_highlighting(only_filetypes)
    vim.schedule(function()
        for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
            if vim.api.nvim_buf_is_loaded(bufnr) then
                local filetype = vim.bo[bufnr].filetype
                if vim.tbl_contains(only_filetypes, filetype) then
                    start_highlighting(bufnr, filetype)
                end
            end
        end
    end)
end

-- `install` is asynchronous. Without retrying after it completes, a buffer
-- opened before its parser is ready gets one failed `treesitter.start()` call
-- and remains unhighlighted until it is reopened. Prioritize the TypeScript
-- parsers so a first-time setup does not wait for unrelated parsers first.
treesitter.install(priority_languages):await(function()
    retry_highlighting({ "typescript", "typescriptreact" })
end)

local remaining_languages = vim.tbl_filter(function(language)
    return not vim.tbl_contains(priority_languages, language)
end, languages)

-- The installer skips parsers that are already present, so this is cheap on
-- later starts while keeping the rest of the configured languages available.
treesitter.install(remaining_languages):await(function()
    retry_highlighting(filetypes)
end)

vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("n_treesitter", { clear = true }),
    pattern = filetypes,
    callback = function(event)
        start_highlighting(event.buf, event.match)
    end,
    desc = "Enable Tree-sitter highlighting and indentation",
})
