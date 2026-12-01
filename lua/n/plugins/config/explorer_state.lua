local M = {}
local restored = {}
local leaving = false
local directory = vim.fn.stdpath("state") .. "/explorer/"

local function state_file()
    return directory .. vim.fn.sha256(vim.fn.getcwd()) .. ".json"
end

local function read()
    local ok, state = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(state_file()), "\n"))
    end)
    if ok and type(state) == "table" and type(state.cwd) == "string"
        and type(state.expanded) == "table" and vim.fn.isdirectory(state.cwd) == 1 then
        return state
    end
end

function M.configure(opts)
    local state = read()
    if not opts.cwd and state then
        opts.cwd = state.cwd
    end
    return require("snacks.picker.source.explorer").setup(opts)
end

function M.restore(picker)
    local cwd = picker:cwd()
    if restored[cwd] then
        return
    end
    restored[cwd] = true
    local state = read()
    if not state or state.cwd ~= cwd then
        return
    end

    -- Initialize first: Snacks otherwise opens the current file's parents
    -- after our restore, including folders the user deliberately collapsed.
    local source = require("snacks.picker.source.explorer").get_state(picker)
    local tree = require("snacks.explorer.tree")
    tree:close_all(cwd)
    for _, path in ipairs(state.expanded) do
        if type(path) == "string" and tree:in_cwd(cwd, path) and vim.fn.isdirectory(path) == 1 then
            -- Preserve expanded descendants underneath a collapsed parent too.
            tree:find(path).open = true
        end
    end
    source.on_find = function()
        if picker.closed then
            return
        end
        local cursor, top
        for item, index in picker:iter() do
            if item.file == state.cursor then
                cursor = index
            end
            if item.file == state.top then
                top = index
            end
        end
        if cursor then
            picker.list:view(cursor, top)
        end
    end
end

function M.save(picker, open)
    if leaving then
        return
    end
    local tree = require("snacks.explorer.tree")
    local root = tree:node(picker:cwd())
    if not root then
        return
    end
    local expanded = {}
    -- Walk cached nodes only; saving must not scan unopened directories.
    tree:walk(root, function(node)
        if node.dir and node.open then
            expanded[#expanded + 1] = node.path
        end
    end, { all = true })
    local cursor = picker:current({ resolve = false })
    local top = picker.list:get(picker.list.top)
    local state = {
        cwd = picker:cwd(),
        open = open,
        expanded = expanded,
        cursor = cursor and cursor.file,
        top = top and top.file,
    }
    local ok, err = pcall(function()
        vim.fn.mkdir(directory, "p")
        local file = state_file()
        local temporary = file .. "." .. vim.fn.getpid() .. ".tmp"
        vim.fn.writefile({ vim.json.encode(state) }, temporary)
        assert(vim.uv.fs_rename(temporary, file))
    end)
    if not ok then
        vim.notify("Could not save explorer state: " .. tostring(err), vim.log.levels.WARN)
    end
end

function M.setup()
    local group = vim.api.nvim_create_augroup("n_explorer_state", { clear = true })
    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = group,
        callback = function()
            for _, picker in ipairs(Snacks.picker.get({ source = "explorer", tab = false })) do
                M.save(picker, true)
            end
            -- Ignore subsequent window cleanup so quitting preserves visibility.
            leaving = true
        end,
        desc = "Save explorer folders and position before quitting",
    })
    vim.api.nvim_create_autocmd("VimEnter", {
        group = group,
        once = true,
        callback = function()
            vim.schedule(function()
                if #vim.api.nvim_list_uis() == 0 or vim.o.diff or vim.tbl_contains(vim.v.argv, "-")
                    or (vim.bo.buftype ~= "" and vim.bo.filetype ~= "snacks_dashboard")
                    or vim.tbl_contains({ "gitcommit", "gitrebase" }, vim.bo.filetype) then
                    return
                end
                local state = read()
                if state and state.open and #Snacks.picker.get({ source = "explorer" }) == 0 then
                    Snacks.explorer({ cwd = state.cwd, focus = false })
                end
            end)
        end,
        desc = "Reopen the explorer when it was open last time",
    })
end

return M
