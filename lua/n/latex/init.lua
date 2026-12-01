local M = {}
local texlab_configured = false
local luasnip

local function executable(name)
    return vim.fn.executable(name) == 1
end

local function load_plugin(name)
    local ok, lazy = pcall(require, "lazy")
    if not ok then
        return false, "lazy.nvim is unavailable"
    end

    local loaded, result = pcall(lazy.load, { plugins = { name } })
    return loaded, result
end

local function configure_vimtex()
    vim.g.vimtex_compiler_method = "latexmk"
    vim.g.vimtex_compiler_latexmk = {
        aux_dir = "",
        out_dir = "",
        callback = 1,
        continuous = 1,
        executable = "latexmk",
        options = {
            "-pdf",
            "-verbose",
            "-file-line-error",
            "-synctex=1",
            "-interaction=nonstopmode",
        },
    }
    vim.g.vimtex_quickfix_mode = 0
    vim.g.vimtex_syntax_conceal_disable = 1

    -- The browser preview handles viewing and both SyncTeX directions.
    vim.g.vimtex_view_enabled = 0

    local ok, error_message = load_plugin("vimtex")
    if not ok then
        vim.schedule(function()
            vim.notify(
                "LaTeX mode: VimTeX is not installed yet (run :Lazy sync)",
                vim.log.levels.WARN
            )
        end)
        return false, error_message
    end

    return true
end

local function configure_texlab()
    if texlab_configured then
        return
    end

    if not executable("texlab") then
        vim.schedule(function()
            vim.notify(
                "LaTeX mode: texlab is missing; completion and LSP diagnostics are unavailable",
                vim.log.levels.WARN
            )
        end)
        return
    end

    texlab_configured = true

    local capabilities = vim.lsp.protocol.make_client_capabilities()
    local blink_ok, blink = pcall(require, "blink.cmp")
    if blink_ok then
        capabilities = blink.get_lsp_capabilities(capabilities)
    end

    vim.lsp.config("texlab", {
        capabilities = capabilities,
        settings = {
            texlab = {
                build = {
                    onSave = false,
                },
                chktex = {
                    onEdit = true,
                    onOpenAndSave = true,
                },
            },
        },
    })
    vim.lsp.enable("texlab")
end

local function configure_luasnip()
    local loaded, error_message = load_plugin("LuaSnip")
    if not loaded then
        vim.schedule(function()
            vim.notify(
                "LaTeX mode: LuaSnip is not installed yet (run :Lazy sync)",
                vim.log.levels.WARN
            )
        end)
        return false, error_message
    end

    luasnip = require("luasnip")
    luasnip.config.setup({
        enable_autosnippets = true,
        update_events = { "TextChanged", "TextChangedI" },
        region_check_events = { "CursorMoved", "CursorHold", "InsertEnter" },
        delete_check_events = { "TextChanged", "InsertLeave" },
    })
    require("n.latex.snippets").setup(luasnip)

    return true
end

local function vimtex_command(command)
    return function()
        if vim.fn.exists(":" .. command) == 2 then
            vim.cmd(command)
        else
            vim.notify("LaTeX mode: :" .. command .. " is unavailable", vim.log.levels.WARN)
        end
    end
end

local function latex_enter()
    local line = vim.api.nvim_get_current_line()
    local column = vim.api.nvim_win_get_cursor(0)[2]
    if vim.fn.pumvisible() == 0
        and line:sub(1, column):match("\\%[$")
        and line:sub(column + 1, column + 2) == "\\]" then
        return vim.keycode("<C-g>u<CR><CR><Up>")
    end
    return require("nvim-autopairs").completion_confirm()
end

local function configure_buffer(event)
    local buffer = event.buf

    configure_texlab()

    vim.bo[buffer].spelllang = "en_us"
    vim.bo[buffer].textwidth = 0

    local window = vim.fn.bufwinid(buffer)
    if window ~= -1 then
        vim.api.nvim_set_option_value("spell", true, { win = window })
        vim.api.nvim_set_option_value("wrap", true, { win = window })
        vim.api.nvim_set_option_value("linebreak", true, { win = window })
        vim.api.nvim_set_option_value("breakindent", true, { win = window })
        vim.api.nvim_set_option_value("conceallevel", 0, { win = window })
        vim.api.nvim_set_option_value("concealcursor", "", { win = window })
    end

    local map_options = { buffer = buffer, silent = true }
    vim.keymap.set("i", "<CR>", latex_enter, {
        buffer = buffer,
        expr = true,
        replace_keycodes = false,
        desc = "Expand display math onto separate lines",
    })
    if luasnip then
        vim.keymap.set({ "i", "s" }, "<Tab>", function()
            if luasnip.expand_or_jumpable() then
                luasnip.expand_or_jump()
                return
            end

            if vim.snippet.active({ direction = 1 }) then
                vim.snippet.jump(1)
                return
            end

            local blink_ok, blink = pcall(require, "blink.cmp")
            if blink_ok and blink.is_visible() then
                blink.select_and_accept()
                return
            end

            vim.api.nvim_feedkeys(vim.keycode("<Tab>"), "n", false)
        end, vim.tbl_extend("force", map_options, { desc = "Jump through LaTeX snippet" }))

        vim.keymap.set({ "i", "s" }, "<S-Tab>", function()
            if luasnip.jumpable(-1) then
                luasnip.jump(-1)
                return
            end

            if vim.snippet.active({ direction = -1 }) then
                vim.snippet.jump(-1)
                return
            end

            vim.api.nvim_feedkeys(vim.keycode("<S-Tab>"), "n", false)
        end, vim.tbl_extend("force", map_options, { desc = "Jump backward through LaTeX snippet" }))
    end
    vim.keymap.set("n", "<localleader>ll", vimtex_command("VimtexCompile"),
        vim.tbl_extend("force", map_options, { desc = "LaTeX: compile/watch" }))
    vim.keymap.set("n", "<localleader>lv", require("n.latex.preview").open,
        vim.tbl_extend("force", map_options, { desc = "LaTeX: Chrome PDF preview / forward search" }))
    vim.keymap.set("n", "<localleader>lk", vimtex_command("VimtexStop"),
        vim.tbl_extend("force", map_options, { desc = "LaTeX: stop compiler" }))
    vim.keymap.set("n", "<localleader>le", vimtex_command("VimtexErrors"),
        vim.tbl_extend("force", map_options, { desc = "LaTeX: compiler errors" }))
    vim.keymap.set("n", "<localleader>lc", vimtex_command("VimtexClean"),
        vim.tbl_extend("force", map_options, { desc = "LaTeX: clean build files" }))
    vim.keymap.set("n", "<localleader>lt", vimtex_command("VimtexTocToggle"),
        vim.tbl_extend("force", map_options, { desc = "LaTeX: table of contents" }))
end

local function configure_autocommands(vimtex_loaded)
    local group = vim.api.nvim_create_augroup("NLaTeXMode", { clear = true })

    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = group,
        callback = require("n.latex.preview").stop_all,
        desc = "Stop LaTeX browser preview servers",
    })

    vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "VimtexEventCompileSuccess",
        callback = require("n.latex.preview").on_compile,
        desc = "Forward search after the first PDF build",
    })

    vim.api.nvim_create_autocmd("FileType", {
        group = group,
        pattern = { "tex", "plaintex" },
        callback = configure_buffer,
        desc = "Enable fast math note editing",
    })

    if vimtex_loaded then
        vim.api.nvim_create_autocmd("User", {
            group = group,
            pattern = "VimtexEventInitPost",
            callback = function(event)
                if #vim.api.nvim_list_uis() == 0
                    or not executable("latexmk")
                    or vim.fn.exists(":VimtexCompile") ~= 2
                    or vim.b[event.buf].n_latex_compiler_started
                then
                    return
                end

                vim.b[event.buf].n_latex_compiler_started = true
                vim.schedule(function()
                    if vim.api.nvim_buf_is_valid(event.buf) then
                        vim.api.nvim_buf_call(event.buf, function()
                            vim.cmd("silent VimtexCompile")
                        end)
                    end
                end)
            end,
            desc = "Start continuous latexmk compilation",
        })
    end
end

function M.setup()
    local vimtex_loaded = configure_vimtex()
    configure_luasnip()
    configure_autocommands(vimtex_loaded)
end

return M
