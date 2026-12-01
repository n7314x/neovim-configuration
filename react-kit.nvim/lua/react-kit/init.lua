local config_module = require("react-kit.config")
local actions = require("react-kit.actions")

local M = {
    config = nil,
}

local function recreate_command(name, callback, description)
    pcall(vim.api.nvim_del_user_command, name)
    vim.api.nvim_create_user_command(name, callback, { desc = description })
end

local function setup_commands(config)
    recreate_command("ReactKitFormat", function()
        actions.format(0, config)
    end, "Format the current buffer with Prettier")

    recreate_command("ReactKitOrganizeImports", function()
        actions.organize_imports(0)
    end, "Organize TypeScript/JavaScript imports")

    recreate_command("ReactKitInlayHints", function()
        actions.toggle_inlay_hints(0)
    end, "Toggle inlay hints in the current buffer")

    recreate_command("ReactKitInfo", function()
        local clients = vim.tbl_map(function(client)
            return client.name
        end, vim.lsp.get_clients({ bufnr = 0 }))
        local message = #clients > 0 and table.concat(clients, ", ") or "none"
        vim.notify("Attached LSP clients: " .. message, vim.log.levels.INFO, {
            title = "react-kit.nvim",
        })
    end, "Show react-kit.nvim status for the current buffer")
end

function M.setup(options)
    if vim.fn.has("nvim-0.12") ~= 1 then
        error("react-kit.nvim requires Neovim 0.12 or newer")
    end

    local config = config_module.resolve(options)
    M.config = config

    require("react-kit.highlights").setup(config)
    require("react-kit.integrations").setup_tags(config)
    require("react-kit.integrations").setup_completion(config)
    require("react-kit.integrations").setup_formatting(config)
    require("react-kit.lsp").setup(config)
    if config.preview.enabled then
        require("react-kit.preview").setup(config.preview)
    end
    setup_commands(config)
end

return M
