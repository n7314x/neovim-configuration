local diagnostic_config = vim.diagnostic.config()
local signs = diagnostic_config.signs
if type(signs) ~= "table" then
    signs = {}
end

local float = diagnostic_config.float
if type(float) ~= "table" then
    float = {}
end

local function related_location(information)
    local location = information.location
    if type(location) ~= "table" or type(location.uri) ~= "string" then
        return nil
    end

    local ok, filename = pcall(vim.uri_to_fname, location.uri)
    filename = ok and vim.fn.fnamemodify(filename, ":~:.") or location.uri

    local start = location.range and location.range.start
    if type(start) == "table" then
        return string.format("%s:%d:%d", filename, start.line + 1, start.character + 1)
    end

    return filename
end

local function format_diagnostic(diagnostic)
    local lines = { diagnostic.message }
    local metadata = {}

    if diagnostic.source and diagnostic.source ~= "" then
        metadata[#metadata + 1] = tostring(diagnostic.source)
    end
    if diagnostic.code ~= nil and diagnostic.code ~= "" then
        metadata[#metadata + 1] = tostring(diagnostic.code)
    end
    if #metadata > 0 then
        lines[#lines + 1] = "[" .. table.concat(metadata, " · ") .. "]"
    end

    local lsp_diagnostic = diagnostic.user_data and diagnostic.user_data.lsp
    local related = lsp_diagnostic and lsp_diagnostic.relatedInformation
    if type(related) == "table" and #related > 0 then
        lines[#lines + 1] = "Related:"
        for _, information in ipairs(related) do
            local location = related_location(information)
            local message = tostring(information.message or "")
            lines[#lines + 1] = location and ("  " .. location .. " — " .. message)
                or ("  " .. message)
        end
    end

    return table.concat(lines, "\n")
end

vim.diagnostic.config({
    signs = vim.tbl_deep_extend("force", signs, {
        linehl = {
            [vim.diagnostic.severity.ERROR] = "DiagnosticLineError",
        },
    }),
    float = vim.tbl_deep_extend("force", float, {
        source = false,
        format = format_diagnostic,
    }),
})
