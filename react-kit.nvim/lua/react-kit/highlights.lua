local M = {}

local function apply(config)
    for name, value in pairs(config.highlights) do
        if value ~= false then
            vim.api.nvim_set_hl(0, name, value)
        end
    end

    for name, link in pairs(config.highlight_links) do
        if link ~= false then
            vim.api.nvim_set_hl(0, name, { link = link })
        end
    end
end

function M.setup(config)
    apply(config)

    local group = vim.api.nvim_create_augroup("ReactKitHighlights", { clear = true })
    vim.api.nvim_create_autocmd("ColorScheme", {
        group = group,
        desc = "Reapply react-kit.nvim highlights",
        callback = function()
            apply(config)
        end,
    })
end

return M
