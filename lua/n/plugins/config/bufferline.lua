local function delete_buffer(bufnr)
    bufnr = tonumber(bufnr) or vim.api.nvim_get_current_buf()

    if _G.Snacks then
        _G.Snacks.bufdelete(bufnr)
        return
    end

    vim.api.nvim_buf_delete(bufnr, { force = false })
end

local bufferline = require("bufferline")

bufferline.setup({
    highlights = require("catppuccin.special.bufferline").get_theme(),
    options = {
        mode = "buffers",
        diagnostics = "nvim_lsp",
        diagnostics_update_in_insert = false,
        diagnostics_indicator = function(count, level)
            local icon = level:match("error") and " "
                or level:match("warning") and " "
                or " "
            return " " .. icon .. count
        end,
        indicator = {
            style = "underline",
        },
        separator_style = "thin",
        modified_icon = "●",
        left_trunc_marker = "",
        right_trunc_marker = "",
        show_buffer_close_icons = true,
        show_close_icon = false,
        always_show_bufferline = false,
        close_command = delete_buffer,
        right_mouse_command = delete_buffer,
        hover = {
            enabled = true,
            delay = 180,
            reveal = {
                "close",
            },
        },
        offsets = {
            {
                filetype = "neo-tree",
                text = "  󰙅  EXPLORER",
                text_align = "left",
                separator = true,
            },
        },
        custom_filter = function(bufnr)
            return vim.bo[bufnr].filetype ~= "alpha"
        end,
    },
})

local max_open_buffers = 3
local limit_check_pending = false
local enforcing_limit = false
local blocked_buffer

local function bufferline_elements()
    -- Bufferline refreshes its public left-to-right element list while rendering.
    pcall(vim.cmd, "redrawtabline")

    local ok, result = pcall(bufferline.get_elements)
    if not ok or type(result) ~= "table" or type(result.elements) ~= "table" then
        return {}
    end

    return result.elements
end

local function listed_buffer(bufnr)
    return vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].buflisted
end

local function explain_blocked_buffer(bufnr)
    if bufnr == vim.api.nvim_get_current_buf() then
        return "it is currently focused"
    end

    if vim.bo[bufnr].modified then
        return "it has unsaved changes"
    end

    return "it is a special buffer"
end

local function enforce_buffer_limit()
    if enforcing_limit then
        return
    end

    enforcing_limit = true

    local ok, err = pcall(function()
        local elements = bufferline_elements()

        while #elements > max_open_buffers do
            local leftmost = elements[1].id
            local can_close = listed_buffer(leftmost)
                and leftmost ~= vim.api.nvim_get_current_buf()
                and not vim.bo[leftmost].modified
                and vim.bo[leftmost].buftype == ""

            if not can_close then
                if blocked_buffer ~= leftmost then
                    blocked_buffer = leftmost
                    vim.notify(
                        "Kept the left-most tab because " .. explain_blocked_buffer(leftmost) .. ".",
                        vim.log.levels.WARN,
                        { title = "Three-tab limit" }
                    )
                end
                return
            end

            delete_buffer(leftmost)

            if listed_buffer(leftmost) then
                return
            end

            blocked_buffer = nil
            elements = bufferline_elements()
        end

        blocked_buffer = nil
    end)

    enforcing_limit = false

    if not ok then
        vim.notify("Could not enforce the three-tab limit: " .. err, vim.log.levels.ERROR, {
            title = "Bufferline",
        })
    end
end

local function schedule_buffer_limit_check()
    if limit_check_pending then
        return
    end

    limit_check_pending = true
    vim.schedule(function()
        limit_check_pending = false
        enforce_buffer_limit()
    end)
end

local buffer_limit_group = vim.api.nvim_create_augroup("BufferlineThreeTabLimit", { clear = true })
vim.api.nvim_create_autocmd({ "BufAdd", "BufEnter", "BufWritePost" }, {
    group = buffer_limit_group,
    callback = schedule_buffer_limit_check,
})

schedule_buffer_limit_check()

vim.keymap.set("n", "[b", "<cmd>BufferLineCyclePrev<CR>", {
    silent = true,
    desc = "Previous buffer",
})

vim.keymap.set("n", "]b", "<cmd>BufferLineCycleNext<CR>", {
    silent = true,
    desc = "Next buffer",
})

vim.keymap.set("n", "<leader>bp", "<cmd>BufferLinePick<CR>", {
    silent = true,
    desc = "Pick buffer",
})

vim.keymap.set("n", "<leader>bd", function()
    delete_buffer(vim.api.nvim_get_current_buf())
end, { silent = true, desc = "Delete buffer" })
