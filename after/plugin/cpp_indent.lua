local group = vim.api.nvim_create_augroup("n_cpp_indent", { clear = true })

vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "cpp",
    callback = function()
        -- Tree-sitter indentation currently returns column 0 for nested C++.
        -- Let Neovim's C++ indent script and cindent handle these buffers.
        vim.opt_local.indentexpr = ""
        vim.opt_local.autoindent = true
        vim.opt_local.cindent = true

        -- Use one shift for continued expressions and align a closing
        -- parenthesis with the line containing its matching opener.
        vim.opt_local.cinoptions = "(s,m1"
    end,
})
