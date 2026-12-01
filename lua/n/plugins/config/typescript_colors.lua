-- Explicit, language-scoped colors keep TS/TSX readable before LSP attaches.
-- Semantic tokens use the same palette so server startup does not wash out
-- Tree-sitter's colors. Tokyo Night reapplies this on every colorscheme load.
return function(highlights, colors)
    local palette = {
        variable = "#b4befe",
        ["variable.builtin"] = colors.red,
        ["variable.parameter"] = colors.yellow,
        ["variable.member"] = colors.cyan,
        constant = colors.orange,
        ["constant.builtin"] = colors.orange,
        ["module"] = colors.blue1,
        ["module.builtin"] = colors.blue1,
        ["type"] = colors.teal,
        ["type.builtin"] = colors.teal,
        ["type.definition"] = colors.teal,
        ["type.qualifier"] = colors.purple,
        ["function"] = colors.blue,
        ["function.call"] = colors.blue,
        ["function.builtin"] = colors.blue,
        ["function.method"] = colors.blue,
        ["function.method.call"] = colors.blue,
        constructor = colors.teal,
        keyword = colors.purple,
        ["keyword.import"] = colors.magenta,
        ["keyword.export"] = colors.magenta,
        ["keyword.type"] = colors.purple,
        ["keyword.modifier"] = colors.purple,
        ["keyword.function"] = colors.purple,
        ["keyword.return"] = colors.magenta,
        ["keyword.conditional"] = colors.magenta,
        ["keyword.conditional.ternary"] = colors.magenta,
        ["keyword.repeat"] = colors.magenta,
        ["keyword.exception"] = colors.magenta,
        ["keyword.operator"] = colors.purple,
        operator = colors.blue5,
        string = colors.green,
        ["string.documentation"] = colors.green,
        ["string.escape"] = colors.orange,
        ["string.regexp"] = colors.blue6,
        ["string.special"] = colors.orange,
        ["string.special.url"] = colors.green1,
        number = colors.orange,
        ["number.float"] = colors.orange,
        boolean = colors.orange,
        comment = colors.comment,
        ["comment.documentation"] = colors.comment,
        ["punctuation.bracket"] = colors.blue7,
        ["punctuation.delimiter"] = colors.blue5,
        ["punctuation.special"] = colors.magenta,
        tag = colors.teal,
        ["tag.builtin"] = colors.red,
        ["tag.attribute"] = colors.yellow,
        ["tag.delimiter"] = colors.blue7,
        attribute = colors.yellow,
        label = colors.magenta,
        ["markup.raw"] = colors.green,
        spell = colors.fg,
    }

    for _, language in ipairs({ "typescript", "tsx" }) do
        for capture, color in pairs(palette) do
            highlights["@" .. capture .. "." .. language] = {
                fg = color,
                bold = capture == "function" or capture == "tag",
                italic = capture == "comment" or capture == "comment.documentation",
            }
        end
    end

    local semantic = {
        variable = "variable",
        parameter = "variable.parameter",
        property = "variable.member",
        enumMember = "constant",
        ["function"] = "function",
        method = "function.method",
        class = "type",
        interface = "type",
        enum = "type",
        struct = "type",
        type = "type",
        typeParameter = "type",
        namespace = "module",
        decorator = "attribute",
    }
    for _, filetype in ipairs({ "typescript", "typescriptreact" }) do
        for token, capture in pairs(semantic) do
            highlights["@lsp.type." .. token .. "." .. filetype] = {
                fg = palette[capture],
                bold = token == "function" or token == "method",
            }
        end
        highlights["@lsp.typemod.variable.defaultLibrary." .. filetype] = { fg = colors.red }
        highlights["@lsp.typemod.variable.readonly." .. filetype] = { fg = colors.orange }
    end
end
