-- Run with the real user config and a .nexa file on the command line.
local function run()
    local runtime = vim.fn.stdpath("config") .. "/nexa.nvim"
    local root = vim.env.NEXA_COMPILER_ROOT or vim.fn.expand("~/coding/languages/nexa")
    assert(vim.g.colors_name == "tokyonight-night", "Existing theme must remain active")
    assert(vim.g.loaded_nexa == 1, "Local plugin must load automatically")
    assert(require("lazy.core.config").plugins["nexa.nvim"].dir == runtime)
    assert(vim.bo.filetype == "nexa", "Initial file must be detected automatically")
    assert(vim.bo.syntax == "nexa" and vim.b.current_syntax == "nexa")
    for _, path in ipairs(vim.opt.runtimepath:get()) do
        assert(not path:find(root .. "/editors", 1, true), "Compiler runtime dependency: " .. path)
    end
    for _, file in ipairs({ "ftdetect/nexa.vim", "syntax/nexa.vim" }) do
        local paths = vim.api.nvim_get_runtime_file(file, true)
        assert(#paths == 1 and paths[1] == runtime .. "/" .. file, "Duplicate/missing " .. file)
    end

    local function expect_token(token, expected)
        for row, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
            local column = line:find(token, 1, true)
            if column then
                local actual = vim.fn.synIDattr(vim.fn.synID(row, column, 1), "name")
                assert(actual == expected, token .. ": " .. actual .. " ~= " .. expected)
                return
            end
        end
        error("Missing token: " .. token)
    end

    local function palette()
        local colors = vim.fn["nexa#palette"]()
        assert(colors.state == "#F43F5E")
        for name, spec in pairs(vim.fn["nexa#groups"]()) do
            local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
            assert(hl.fg == tonumber(colors[spec[1]]:sub(2), 16), "Wrong color: " .. name)
            if spec[1] == "state" then
                assert(not hl.bold and hl.ctermfg == 203, "Wrong Crimson style: " .. name)
            end
        end
    end

    for _, file in ipairs({ "control-flow.nexa", "counter.nexa" }) do
        vim.cmd.edit(root .. "/examples/" .. file)
        vim.wait(200, function() return false end)
        assert(vim.bo.filetype == "nexa" and vim.bo.syntax == "nexa")
        assert(vim.b.current_syntax == "nexa" and vim.bo.commentstring == "// %s")
        assert(not vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()], "Vim fallback expected")
        if file == "control-flow.nexa" then
            expect_token("factorial", "nexaFunction")
            expect_token("when", "nexaKeyword")
            expect_token("each", "nexaKeyword")
            expect_token("while", "nexaKeyword")
        else
            expect_token("Counter", "nexaComponentName")
            expect_token("state", "nexaStateKeyword")
            expect_token("count", "nexaStateName")
            expect_token("on:click", "nexaEventAttribute")
        end
        palette()
    end

    local theme = {}
    for _, name in ipairs({ "Normal", "Keyword", "Function", "Comment", "@function", "@keyword", "@tag.tsx" }) do
        theme[name] = vim.api.nvim_get_hl(0, { name = name, link = false })
    end
    vim.cmd.colorscheme("tokyonight-night")
    palette()
    for name, hl in pairs(theme) do
        assert(vim.deep_equal(hl, vim.api.nvim_get_hl(0, { name = name, link = false })), "Changed theme group: " .. name)
    end

    vim.cmd.edit(vim.fn.tempname() .. ".nexa")
    assert(vim.bo.filetype == "nexa" and vim.bo.syntax == "nexa", "New-file detection failed")
    assert(vim.b.current_syntax == "nexa")
    assert(vim.v.errmsg == "", vim.v.errmsg)
end

local ok, err = pcall(run)
if not ok then
    io.stderr:write(tostring(err) .. "\n")
    vim.cmd("cquit")
else
    print("PASS installed Nexa: examples, detection, Spectrum, Crimson, theme reload, startup")
    vim.cmd("qa!")
end
