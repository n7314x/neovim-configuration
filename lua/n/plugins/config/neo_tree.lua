-- Neo-tree clears netrw's FileExplorer group during setup. Netrw is disabled
-- before plugins load, so create the empty group first to keep v:errmsg clean.
vim.api.nvim_create_augroup("FileExplorer", { clear = false })

local function highlight_selected_row()
    vim.api.nvim_set_hl(0, "NeoTreeCursorLine", {
        link = "Visual",
    })
end

local function file_icon(icon, node, state)
    if node.type ~= "file" then
        return icon
    end

    local ok, devicons = pcall(require, "nvim-web-devicons")
    if ok then
        local glyph, highlight = devicons.get_icon(node.name)
        icon.text = glyph or icon.text
        icon.highlight = highlight or icon.highlight
    end

    local git_status = require("neo-tree.git").find_existing_status_code(
        node.path,
        state.git_base_by_worktree
    )
    if type(git_status) == "table" then
        git_status = git_status[1]
    end
    local has_git_changes = git_status ~= nil and git_status ~= "!"
    local buffer = vim.fn.bufnr(node.path)
    local buffer_modified = buffer >= 0
        and vim.api.nvim_buf_is_valid(buffer)
        and vim.bo[buffer].modified

    if has_git_changes or buffer_modified then
        icon.highlight = "NeoTreeModified"
    end

    return icon
end

local state_file = vim.fn.stdpath("state") .. "/neo-tree-expanded.json"
local restored_roots = setmetatable({}, { __mode = "k" })

local function load_expanded_folders()
    local ok, lines = pcall(vim.fn.readfile, state_file)
    if not ok or #lines == 0 then
        return {}
    end

    local decoded_ok, decoded = pcall(vim.fn.json_decode, table.concat(lines, "\n"))
    if not decoded_ok or type(decoded) ~= "table" or type(decoded.roots) ~= "table" then
        return {}
    end

    return decoded.roots
end

local expanded_folders = load_expanded_folders()

local function save_expanded_folders()
    local manager = require("neo-tree.sources.manager")
    local renderer = require("neo-tree.ui.renderer")

    for _, tabpage in ipairs(vim.api.nvim_list_tabpages()) do
        local state = manager.get_state("filesystem", tabpage)
        if state.path and state.tree then
            expanded_folders[state.path] = renderer.get_expanded_nodes(state.tree, state.path)
        end
    end

    vim.fn.mkdir(vim.fn.fnamemodify(state_file, ":h"), "p")
    local temporary_file = state_file .. ".tmp"
    local encoded = vim.fn.json_encode({ version = 1, roots = expanded_folders })
    if vim.fn.writefile({ encoded }, temporary_file) == 0 then
        (vim.uv or vim.loop).fs_rename(temporary_file, state_file)
    end
end

local function restore_expanded_folders(state)
    local manager = require("neo-tree.sources.manager")
    if not state or state.name ~= "filesystem" or not state.path or not state.tree then
        return
    end

    if restored_roots[state] == state.path then
        return
    end
    restored_roots[state] = state.path

    local saved = expanded_folders[state.path]
    if type(saved) ~= "table" then
        return
    end

    local root_prefix = state.path:sub(-1) == "/" and state.path or state.path .. "/"
    local folders = vim.tbl_filter(function(path)
        return type(path) == "string"
            and (path == state.path or path:sub(1, #root_prefix) == root_prefix)
            and vim.fn.isdirectory(path) == 1
    end, saved)

    if #folders > 0 then
        state.force_open_folders = folders
        manager.navigate(state, state.path)
    end
end

highlight_selected_row()

vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("NeoTreeSelectionHighlight", {
        clear = true,
    }),
    callback = highlight_selected_row,
    desc = "Keep the selected Neo-tree row visible",
})

require("neo-tree").setup({
    close_if_last_window = true,

    popup_border_style = "rounded",

    enable_git_status = true,
    enable_diagnostics = true,

    event_handlers = {
        {
            event = "before_render",
            handler = function(state)
                vim.schedule(function()
                    restore_expanded_folders(state)
                end)
            end,
        },
        {
            event = "neo_tree_buffer_enter",
            handler = function()
                vim.wo.cursorline = true
                vim.wo.cursorlineopt = "line"
            end,
        },
    },

    source_selector = {
        winbar = true,
        statusline = false,
        sources = {
            { source = "filesystem", display_name = " 󰉓 Files " },
            { source = "buffers", display_name = " 󰈚 Buffers " },
            { source = "git_status", display_name = " 󰊢 Git " },
        },
        content_layout = "center",
        tabs_layout = "equal",
        separator = {
            left = "▏",
            right = "▕",
        },
        show_separator_on_edge = true,
    },

    default_component_configs = {
        indent = {
            indent_size = 2,
            padding = 1,
            with_markers = true,
            indent_marker = "│",
            last_indent_marker = "└",
            highlight = "NeoTreeIndentMarker",
        },

        icon = {
            folder_closed = "󰉋",
            folder_open = "󰝰",
            folder_empty = "󰉖",
            default = "󰈙",
            provider = file_icon,
        },

        name = {
            use_git_status_colors = false,
        },

        modified = {
            symbol = "",
        },

        git_status = {
            align = "right",
            symbols = {
                added = "",
                modified = "",
                deleted = "",
                renamed = "",
                untracked = "",
                ignored = "",
                unstaged = "",
                staged = "",
                conflict = "",
            },
        },
    },

    window = {
        position = "left",
        width = 34,

        mappings = {
            ["<space>"] = "none",
            ["<CR>"] = "open",
            ["l"] = "open",
            ["h"] = "close_node",
            ["P"] = {
                "toggle_preview",
                config = {
                    use_float = true,
                    use_image_nvim = false,
                },
            },
            ["a"] = {
                "add",
                config = {
                    show_path = "relative",
                },
            },
            ["A"] = {
                "add_directory",
                config = {
                    show_path = "relative",
                },
            },
            ["d"] = "delete",
            ["r"] = "rename",
            ["y"] = "copy_to_clipboard",
            ["x"] = "cut_to_clipboard",
            ["p"] = "paste_from_clipboard",
            ["q"] = "close_window",
        },
    },

    filesystem = {
        bind_to_cwd = true,
        group_empty_dirs = false,
        follow_current_file = {
            enabled = true,
        },

        use_libuv_file_watcher = true,

        filtered_items = {
            visible = false,
            hide_dotfiles = false,
            hide_gitignored = false,

            hide_by_name = {
                ".git",
            },

            never_show = {
                ".DS_Store",
            },
        },
    },

    buffers = {
        follow_current_file = {
            enabled = true,
        },
    },
})

vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("NeoTreeExpandedFolderPersistence", {
        clear = true,
    }),
    callback = save_expanded_folders,
    desc = "Save Neo-tree expanded folders",
})

vim.api.nvim_create_autocmd("VimEnter", {
    callback = function()
        local path = vim.fn.argv(0)

        if path ~= "" and vim.fn.isdirectory(path) == 1 then
            require("neo-tree.command").execute({
                action = "focus",
                source = "filesystem",
                position = "left",
                dir = path,
            })
        end
    end,
})
