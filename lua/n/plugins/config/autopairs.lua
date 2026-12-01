local autopairs = require("nvim-autopairs")

autopairs.setup({
    enabled = function(bufnr)
        return not vim.b[bufnr].large_file
    end,
})

local javascript_filetypes = {
    javascript = true,
    javascriptreact = true,
    typescript = true,
    typescriptreact = true,
}

local closing_characters = {
    ['"'] = true,
    ["'"] = true,
    [")"] = true,
    ["]"] = true,
    ["}"] = true,
    ["`"] = true,
}

local parser_languages = {
    javascript = "javascript",
    javascriptreact = "javascript",
    typescript = "typescript",
    typescriptreact = "tsx",
}

local invalid_call_ancestors = {
    class_heritage = true,
    decorator = true,
}

local function opening_parenthesis_is_call(opts)
    local language = parser_languages[vim.bo[opts.bufnr].filetype]
    if not language or opts.char ~= "(" then
        return false
    end

    -- A semicolon belongs at the end of a statement, never in front of code
    -- which is already to the right of the cursor.
    if not opts.line:sub(opts.col):match("^%s*$") then
        return false
    end

    local cursor = vim.api.nvim_win_get_cursor(0)
    local row = cursor[1] - 1
    local column = opts.col - 1
    local line_count = vim.api.nvim_buf_line_count(opts.bufnr)
    local first_line = math.max(0, row - 50)
    local last_line = math.min(line_count, row + 51)
    local lines = vim.api.nvim_buf_get_lines(opts.bufnr, first_line, last_line, false)
    local local_row = row - first_line

    -- Parse a temporary version containing the closing parenthesis. This lets
    -- Tree-sitter distinguish calls from if/for/function/method parentheses.
    -- Only parse nearby context: reparsing the entire buffer on every `(` was
    -- the main source of insert-mode lag as files grew.
    lines[local_row + 1] = opts.text:sub(1, opts.col) .. ")" .. opts.text:sub(opts.col + 1)

    local parser_ok, parser = pcall(
        vim.treesitter.get_string_parser,
        table.concat(lines, "\n"),
        language
    )
    if not parser_ok then
        return false
    end

    local tree_ok, trees = pcall(parser.parse, parser)
    if not tree_ok or not trees[1] then
        return false
    end

    local node = trees[1]:root():descendant_for_range(
        local_row,
        column,
        local_row,
        column + 1
    )
    local is_call = false

    while node do
        local node_type = node:type()
        if invalid_call_ancestors[node_type] then
            return false
        end
        if node_type == "call_expression" then
            is_call = true
        end
        node = node:parent()
    end

    return is_call
end

-- Change the normal `()` pair into `();` only when Tree-sitter confirms that
-- the opening parenthesis starts a function call at the end of a statement.
local parenthesis_rule = autopairs.get_rules("(")[1]
if parenthesis_rule then
    parenthesis_rule:replace_endpair(function(opts)
        if opening_parenthesis_is_call(opts) then
            return ");"
        end
        return ")"
    end)
end

local function opening_bracket_is_declaration(opts)
    local filetype = vim.bo[opts.bufnr].filetype
    if not javascript_filetypes[filetype] then
        return false
    end

    if not opts.line:sub(opts.col):match("^%s*$") then
        return false
    end

    local before = opts.line:sub(1, opts.col - 1)
        :gsub("^%s*export%s+", "")
        :gsub("^%s*declare%s+", "")
    if (filetype == "typescript" or filetype == "typescriptreact")
        and before:match("^%s*type%s+[%a_$][%w_$]*.*=%s*$")
    then
        return true
    end
    local keyword, suffix = before:match("^%s*([%a]+)%s+[%a_$][%w_$]*(.-)=%s*$")
    if suffix and not suffix:match("^%s*$") and not suffix:match("^%s*:") then
        return false
    end
    return keyword == "let" or keyword == "const" or keyword == "var"
end

local function opening_quote_is_import_source(opts)
    if not javascript_filetypes[vim.bo[opts.bufnr].filetype] then
        return false
    end

    if opts.char ~= '"' and opts.char ~= "'" then
        return false
    end

    if not opts.line:sub(opts.col):match("^%s*$") then
        return false
    end

    local before = opts.line:sub(1, opts.col - 1)
        :gsub("^%s*import%s+type%s+", "import ")

    return before:match("^%s*import%s*$")
        or before:match("%f[%w]from%s*$")
end

for _, quote in ipairs({ '"', "'" }) do
    local rule = autopairs.get_rules(quote)[1]
    if rule then
        rule:replace_endpair(function(opts)
            if opening_quote_is_import_source(opts) then
                return quote .. ";"
            end
            return quote
        end)
    end
end

for opening, closing in pairs({ ["["] = "]", ["{"] = "}" }) do
    local rule = autopairs.get_rules(opening)[1]
    if rule then
        rule:replace_endpair(function(opts)
            local filetype = vim.bo[opts.bufnr].filetype
            if opening == "[" and (filetype == "tex" or filetype == "plaintex")
                and opts.line:sub(opts.col - 1, opts.col - 1) == "\\" then
                return "\\]"
            end
            if opening_bracket_is_declaration(opts) then
                return closing .. ";"
            end
            return closing
        end)
    end
end

local function smart_semicolon()
    if not javascript_filetypes[vim.bo.filetype] then
        return ";"
    end

    local line = vim.api.nvim_get_current_line()
    local column = vim.api.nvim_win_get_cursor(0)[2]
    local after_cursor = line:sub(column + 1)

    -- If only auto-paired closing characters remain, put the semicolon after
    -- all of them. For example: console.log("text|") -> console.log("text");
    local closing_count = 0
    for index = 1, #after_cursor do
        local character = after_cursor:sub(index, index)
        if closing_characters[character] then
            closing_count = closing_count + 1
        elseif character == ";" and after_cursor:sub(index + 1):match("^%s*$") then
            return string.rep("<Right>", closing_count + 1)
        elseif character:match("%s") and after_cursor:sub(index):match("^%s*$") then
            break
        else
            return ";"
        end
    end

    if closing_count == 0 then
        return ";"
    end

    return string.rep("<Right>", closing_count) .. ";"
end

vim.keymap.set("i", ";", smart_semicolon, {
    expr = true,
    replace_keycodes = true,
    desc = "Insert semicolon after auto-paired closers",
})

local function smart_backspace()
    local line = vim.api.nvim_get_current_line()
    local column = vim.api.nvim_win_get_cursor(0)[2]
    local before_cursor = line:sub(1, column)
    local after_cursor = line:sub(column + 1)

    -- Remove the generated closer and semicolon with its opening character.
    local generated_pair = {
        ["("] = ");",
        ["["] = "];",
        ["{"] = "};",
    }
    if javascript_filetypes[vim.bo.filetype]
        and generated_pair[before_cursor:sub(-1)] == after_cursor:sub(1, 2)
    then
        return vim.api.nvim_replace_termcodes("<C-g>U<BS><Del><Del>", true, false, true)
    end

    return autopairs.autopairs_bs()
end

local function set_smart_backspace(buffer)
    vim.keymap.set("i", "<BS>", smart_backspace, {
        buffer = buffer,
        expr = true,
        replace_keycodes = false,
        desc = "Delete auto-paired closer and semicolon",
    })
end

set_smart_backspace(0)

vim.api.nvim_create_autocmd({ "BufEnter", "FileType" }, {
    group = vim.api.nvim_create_augroup("n_smart_typescript_pairs", { clear = true }),
    callback = function(event)
        set_smart_backspace(event.buf)
    end,
})
