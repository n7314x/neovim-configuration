-- Keep expensive trees hidden without repository-wide Git scans. I temporarily
-- shows them. Build output stays visible and Snacks only reads it when expanded.
local generated = {
    ".git", "node_modules", ".next", ".nuxt", ".output", ".cache",
    ".turbo", ".vercel", "out", "coverage",
    "__pycache__", ".venv", "public/uploads", "logs",
}

return {
    config = function(opts)
        return require("n.plugins.config.explorer_state").configure(opts)
    end,
    finder = function(opts, ctx)
        require("n.plugins.config.explorer_state").restore(ctx.picker)
        -- Searching uses recursive fd instead of the lazy tree. Prune build
        -- output there so typing a search cannot crawl generated files.
        if not ctx.filter:is_empty() then
            opts = vim.tbl_extend("force", opts, {
                exclude = vim.list_extend(vim.deepcopy(opts.exclude or {}), { "build", "dist" }),
            })
        end
        local finder = require("snacks.picker.source.explorer").explorer(opts, ctx)
        return function(cb)
            finder(cb)
            -- Snacks registers watches before scanning. Sync them afterwards
            -- too, including the initial root and paths that became folders.
            if opts.watch and not ctx.picker.closed then
                require("snacks.explorer.watch").watch()
            end
        end
    end,
    on_close = function(picker)
        require("n.plugins.config.explorer_state").save(picker, false)
    end,
    auto_close = false,
    hidden = true,
    ignored = false,
    exclude = generated,
    -- Invalidate the cached tree when paths are added, removed, or change type.
    watch = true,
    git_status = false,
    git_untracked = false,
    diagnostics = false,
    follow_file = false,
    actions = {
        explorer_toggle_generated = function(picker)
            picker.opts.ignored = not picker.opts.ignored
            picker.opts.exclude = picker.opts.ignored and { ".git" } or vim.deepcopy(generated)
            picker.list:set_target()
            picker:find()
        end,
    },
    win = {
        list = { keys = { I = "explorer_toggle_generated" } },
        input = { keys = { ["<a-i>"] = { "explorer_toggle_generated", mode = { "n", "i" } } } },
    },
    formatters = { file = { git_status_hl = false } },
    layout = {
        preset = "sidebar",
        preview = false,
        auto_hide = { "input" },
    },
}
