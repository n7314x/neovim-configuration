local M = {}

local function in_mathzone()
    if vim.bo.filetype ~= "tex" or vim.fn.exists("*vimtex#syntax#in_mathzone") ~= 1 then
        return false
    end

    return vim.fn["vimtex#syntax#in_mathzone"]() == 1
end

function M.setup(ls)
    local s = ls.snippet
    local t = ls.text_node
    local i = ls.insert_node

    local function auto(trigger, nodes, options)
        local context = vim.tbl_extend("force", {
            trig = trigger,
            snippetType = "autosnippet",
            wordTrig = true,
        }, options or {})

        return s(context, nodes)
    end

    local function math_auto(trigger, nodes, options)
        options = vim.tbl_extend("force", {
            condition = in_mathzone,
            show_condition = in_mathzone,
        }, options or {})
        return auto(trigger, nodes, options)
    end

    local snippets = {
        -- These create their own math environment and are safe in prose.
        auto("dm", {
            t({ "\\[", "    " }),
            i(1),
            t({ "", "\\]" }),
            i(0),
        }, { dscr = "Display math" }),
        auto("mm", {
            t("$"),
            i(1),
            t("$"),
            i(0),
        }, { dscr = "Inline math" }),
        auto("sys", {
            t({ "\\[", "\\begin{cases}", "    " }),
            i(1, "equation_1"),
            t({ " \\\\", "    " }),
            i(2, "equation_2"),
            t({ "", "\\end{cases}", "\\]" }),
            i(0),
        }, { dscr = "Displayed system of equations" }),

        -- Everything below expands only when VimTeX reports a math zone.
        math_auto("ff", {
            t("\\frac{"),
            i(1, "numerator"),
            t("}{"),
            i(2, "denominator"),
            t("}"),
            i(0),
        }, { dscr = "Fraction" }),
        math_auto("sq", {
            t("\\sqrt{"),
            i(1, "x"),
            t("}"),
            i(0),
        }, { dscr = "Square root" }),
        math_auto("sr", {
            t("^{"),
            i(1, "power"),
            t("}"),
            i(0),
        }, { dscr = "Superscript", wordTrig = false }),
        math_auto("sb", {
            t("_{"),
            i(1, "index"),
            t("}"),
            i(0),
        }, { dscr = "Subscript", wordTrig = false }),
        math_auto("pa", {
            t("\\left("),
            i(1, "x"),
            t("\\right)"),
            i(0),
        }, { dscr = "Scalable parentheses" }),
        math_auto("br", {
            t("\\left["),
            i(1, "x"),
            t("\\right]"),
            i(0),
        }, { dscr = "Scalable brackets" }),
        math_auto("abs", {
            t("\\left\\lvert "),
            i(1, "x"),
            t(" \\right\\rvert"),
            i(0),
        }, { dscr = "Absolute value" }),
        math_auto("vec", {
            t("\\vec{"),
            i(1, "v"),
            t("}"),
            i(0),
        }, { dscr = "Vector" }),
        math_auto("fn", {
            i(1, "f"),
            t("\\left("),
            i(2, "x"),
            t("\\right)"),
            i(0),
        }, { dscr = "Function" }),
        math_auto("mat", {
            t({ "\\begin{bmatrix}", "    " }),
            i(1, "a"),
            t(" & "),
            i(2, "b"),
            t({ " \\\\", "    " }),
            i(3, "c"),
            t(" & "),
            i(4, "d"),
            t({ "", "\\end{bmatrix}" }),
            i(0),
        }, { dscr = "2 by 2 matrix" }),
        math_auto("m3", {
            t({ "\\begin{bmatrix}", "    " }),
            i(1, "a"), t(" & "), i(2, "b"), t(" & "), i(3, "c"),
            t({ " \\\\", "    " }),
            i(4, "d"), t(" & "), i(5, "e"), t(" & "), i(6, "f"),
            t({ " \\\\", "    " }),
            i(7, "g"), t(" & "), i(8, "h"), t(" & "), i(9, "i"),
            t({ "", "\\end{bmatrix}" }),
            i(0),
        }, { dscr = "3 by 3 matrix" }),
        math_auto("sum", {
            t("\\sum_{"),
            i(1, "i=1"),
            t("}^{"),
            i(2, "n"),
            t("} "),
            i(3, "a_i"),
            i(0),
        }, { dscr = "Summation" }),
        math_auto("int", {
            t("\\int_{"),
            i(1, "a"),
            t("}^{"),
            i(2, "b"),
            t("} "),
            i(3, "f(x)"),
            t("\\,d"),
            i(4, "x"),
            i(0),
        }, { dscr = "Definite integral" }),
        math_auto("lim", {
            t("\\lim_{"),
            i(1, "x"),
            t(" \\to "),
            i(2, "a"),
            t("} "),
            i(3, "f(x)"),
            i(0),
        }, { dscr = "Limit" }),
    }

    local greek = {
        a = "alpha", b = "beta", g = "gamma", d = "delta", e = "epsilon",
        z = "zeta", h = "eta", t = "theta", i = "iota", k = "kappa",
        l = "lambda", m = "mu", n = "nu", x = "xi", p = "pi",
        r = "rho", s = "sigma", u = "upsilon", f = "phi", c = "chi",
        y = "psi", o = "omega",
        G = "Gamma", D = "Delta", T = "Theta", L = "Lambda", X = "Xi",
        P = "Pi", S = "Sigma", U = "Upsilon", F = "Phi", Y = "Psi",
        O = "Omega",
    }

    for trigger, command in pairs(greek) do
        table.insert(snippets, math_auto(";" .. trigger, {
            t("\\" .. command),
            i(0),
        }, {
            dscr = command,
            wordTrig = false,
        }))
    end

    ls.add_snippets("tex", snippets, {
        key = "n-latex-math-autosnippets",
    })
end

return M
