local group = vim.api.nvim_create_augroup("n_core", { clear = true })

vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function()
        vim.highlight.on_yank({ higroup = "IncSearch", timeout = 180 })
    end,
    desc = "Highlight copied text",
})

vim.api.nvim_create_autocmd({ "FocusGained", "TermClose", "TermLeave" }, {
    group = group,
    callback = function()
        if vim.o.buftype ~= "nofile" then
            vim.cmd("checktime")
        end
    end,
    desc = "Reload files changed outside Neovim",
})

vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
        local current = vim.api.nvim_get_current_tabpage()
        vim.cmd("tabdo wincmd =")
        vim.api.nvim_set_current_tabpage(current)
    end,
    desc = "Keep splits balanced after a resize",
})

vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "help", "man", "qf", "checkhealth", "lspinfo", "startuptime" },
    callback = function(event)
        vim.bo[event.buf].buflisted = false
        vim.keymap.set("n", "q", "<cmd>close<cr>", {
            buffer = event.buf,
            silent = true,
            desc = "Close window",
        })
    end,
    desc = "Make utility windows easy to close",
})

vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = {
        "javascript",
        "javascriptreact",
        "typescript",
        "typescriptreact",
        "json",
        "jsonc",
    },
    callback = function()
        vim.opt_local.expandtab = true
        vim.opt_local.tabstop = 2
        vim.opt_local.softtabstop = 2
        vim.opt_local.shiftwidth = 2
    end,
    desc = "Use two-space indentation for web files",
})

vim.diagnostic.config({
    severity_sort = true,
    update_in_insert = false,
    underline = true,
    signs = {
        text = {
            [vim.diagnostic.severity.ERROR] = " ",
            [vim.diagnostic.severity.WARN] = " ",
            [vim.diagnostic.severity.INFO] = " ",
            [vim.diagnostic.severity.HINT] = "󰌵 ",
        },
    },
    virtual_text = {
        spacing = 3,
        source = "if_many",
        prefix = "●",
    },
    float = {
        border = "rounded",
        source = "if_many",
        header = "",
        prefix = "",
    },
})
