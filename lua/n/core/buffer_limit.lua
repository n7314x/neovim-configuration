local M = {}

local max_buffers = 4
local pending = false
local enforcing = false
local warned = false

local function visible_buffers()
    vim.cmd("redrawtabline")
    local ok, result = pcall(require("bufferline").get_elements)
    if not ok or type(result) ~= "table" or type(result.elements) ~= "table" then
        return {}
    end
    return result.elements
end

local function can_close(bufnr)
    return vim.api.nvim_buf_is_valid(bufnr)
        and vim.bo[bufnr].buflisted
        and vim.bo[bufnr].buftype == ""
        and not vim.bo[bufnr].modified
        and bufnr ~= vim.api.nvim_get_current_buf()
end

local function enforce()
    if enforcing then
        return
    end
    enforcing = true

    local elements = visible_buffers()
    while #elements > max_buffers do
        local candidate
        for _, element in ipairs(elements) do
            if can_close(element.id) then
                candidate = element.id
                break
            end
        end
        if not candidate then
            if not warned then
                vim.notify("More than four buffers are open; save or close a modified buffer to make room", vim.log.levels.WARN)
                warned = true
            end
            break
        end

        local ok = pcall(vim.api.nvim_buf_delete, candidate, { force = false })
        if not ok then
            break
        end
        elements = visible_buffers()
    end

    if #elements <= max_buffers then
        warned = false
    end
    enforcing = false
end

function M.setup()
    vim.api.nvim_create_autocmd({ "BufAdd", "BufEnter", "BufWritePost" }, {
        group = vim.api.nvim_create_augroup("n_four_buffer_limit", { clear = true }),
        callback = function()
            if pending then
                return
            end
            pending = true
            vim.schedule(function()
                pending = false
                enforce()
            end)
        end,
        desc = "Keep at most four clean file buffers in the tabline",
    })
    vim.schedule(enforce)
end

return M
