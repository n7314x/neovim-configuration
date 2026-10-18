local M = {}

local dependencies = {
    { "blink.cmp", "blink.cmp" },
    { "conform", "conform.nvim" },
    { "mason", "mason.nvim" },
    { "nvim-treesitter", "nvim-treesitter" },
    { "nvim-ts-autotag", "nvim-ts-autotag" },
}

local executables = {
    "emmet-language-server",
    "prettier",
    "tailwindcss-language-server",
    "typescript-language-server",
    "vscode-css-language-server",
    "vscode-html-language-server",
}

function M.check()
    vim.health.start("react-kit.nvim")

    if vim.fn.has("nvim-0.12") == 1 then
        vim.health.ok("Neovim 0.12+")
    else
        vim.health.error("Neovim 0.12 or newer is required")
    end

    if vim.fn.executable("node") == 1 then
        vim.health.ok("Node.js is executable")
    else
        vim.health.error("Node.js is required by the TypeScript, Tailwind, CSS, HTML, Emmet, and Prettier tools")
    end

    for _, dependency in ipairs(dependencies) do
        local ok = pcall(require, dependency[1])
        if ok then
            vim.health.ok(dependency[2] .. " is available")
        else
            vim.health.error(dependency[2] .. " is missing")
        end
    end

    for _, executable in ipairs(executables) do
        if vim.fn.executable(executable) == 1 then
            vim.health.ok(executable .. " is executable")
        else
            vim.health.warn(executable .. " is not on PATH (Mason can install it)")
        end
    end
end

return M
