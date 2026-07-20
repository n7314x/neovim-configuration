local syntax_by_filetype = {
    html = "html",
    css = "css",
    javascript = "javascript",
    javascriptreact = "javascript",
    typescript = "typescript",
    typescriptreact = "typescript",
    json = "json",
}

local group = vim.api.nvim_create_augroup("web_syntax", { clear = true })

vim.api.nvim_create_autocmd({ "BufEnter", "FileType" }, {
    group = group,
    pattern = "*",
    callback = function(event)
        local syntax = syntax_by_filetype[vim.bo[event.buf].filetype]

        if syntax and vim.bo[event.buf].syntax == "" then
            vim.bo[event.buf].syntax = syntax
        end
    end,
})
