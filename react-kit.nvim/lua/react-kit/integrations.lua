local M = {}

local function require_or_warn(module, feature)
    local ok, dependency = pcall(require, module)
    if ok then
        return dependency
    end

    vim.notify(
        ("react-kit.nvim: %s is unavailable because %s could not be loaded"):format(feature, module),
        vim.log.levels.WARN
    )
end

function M.setup_completion(config)
    if not config.completion.enabled then
        return
    end

    local blink = require_or_warn("blink.cmp", "completion")
    if blink then
        blink.setup(config.completion.config)
    end
end

function M.setup_tags(config)
    if not config.tags.enabled then
        return
    end

    local autotag = require_or_warn("nvim-ts-autotag", "automatic JSX tags")
    if autotag then
        autotag.setup({
            opts = {
                enable_close = config.tags.enable_close,
                enable_rename = config.tags.enable_rename,
                enable_close_on_slash = config.tags.enable_close_on_slash,
            },
        })
    end
end

function M.setup_formatting(config)
    if not config.formatting.enabled then
        return
    end

    local conform = require_or_warn("conform", "Prettier formatting")
    if not conform then
        return
    end

    local formatters_by_ft = {}
    for _, filetype in ipairs(config.formatting.filetypes) do
        formatters_by_ft[filetype] = vim.deepcopy(config.formatting.formatters)
    end

    local format_on_save
    if config.formatting.format_on_save then
        format_on_save = {
            timeout_ms = config.formatting.timeout_ms,
            lsp_format = config.formatting.lsp_format,
        }
    end

    conform.setup({
        formatters_by_ft = formatters_by_ft,
        format_on_save = format_on_save,
    })
end

return M
