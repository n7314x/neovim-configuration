local M = {}

local left_components = { "mark", "sign" }
local right_components = { "fold", "git" }

local function first_sign(signs, components)
    for _, component in ipairs(components) do
        if signs[component] then
            return signs[component]
        end
    end
end

local function line_number(win)
    if vim.v.virtnum ~= 0 then
        return ""
    end

    local number = vim.wo[win].number
    local relative_number = vim.wo[win].relativenumber
    if not (number or relative_number) then
        return ""
    end

    local value
    if number and relative_number and vim.v.relnum == 0 then
        value = vim.v.lnum
    elseif relative_number then
        value = vim.v.relnum
    else
        value = vim.v.lnum
    end

    return "%=" .. value .. " "
end

function M.get(statuscolumn)
    statuscolumn = statuscolumn or require("snacks.statuscolumn")

    local win = vim.g.statusline_winid
    if not win or not vim.api.nvim_win_is_valid(win) then
        return ""
    end

    local number = vim.wo[win].number
    local relative_number = vim.wo[win].relativenumber
    local show_signs = vim.v.virtnum == 0 and vim.wo[win].signcolumn ~= "no"
    local show_folds = vim.v.virtnum == 0 and vim.wo[win].foldcolumn ~= "0"
    if not (show_signs or number or relative_number) then
        return ""
    end

    local buf = vim.api.nvim_win_get_buf(win)
    local regular_signs = {}
    if show_signs or show_folds then
        local wanted = {
            fold = true,
            git = true,
            mark = true,
            sign = show_signs,
        }

        for _, sign in ipairs(statuscolumn.line_signs(win, buf, vim.v.lnum, wanted)) do
            regular_signs[sign.type] = regular_signs[sign.type] or sign
        end
    end

    local left = first_sign(regular_signs, left_components)
    local right = first_sign(regular_signs, right_components)
    if right and right.type == "fold" and regular_signs.git then
        right.texthl = regular_signs.git.texthl
    end

    local left_cell = left and statuscolumn.icon(left) or "  "
    local right_cell = right and statuscolumn.icon(right) or "  "
    if vim.b[buf].snacks_statuscolumn_left == false then
        left_cell = ""
    end
    if vim.b[buf].snacks_statuscolumn_right == false then
        right_cell = ""
    end

    local fold_click = "%@v:lua.require'n.plugins.config.statuscolumn'.click_fold@"

    return table.concat({
        fold_click,
        line_number(win),
        left_cell,
        right_cell,
        "%#WinSeparator#│%* ",
        "%T",
    })
end

function M.click_fold(_, _, button)
    if button == "l" then
        require("snacks.statuscolumn").click_fold()
    end
end

function M.setup()
    local statuscolumn = require("snacks.statuscolumn")
    statuscolumn.setup()
    statuscolumn.get = M.get
    vim.o.statuscolumn = [[%!v:lua.require'snacks.statuscolumn'.get()]]
end

return M
