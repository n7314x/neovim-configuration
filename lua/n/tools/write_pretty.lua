local M = {}
local uv = vim.uv

local root_markers = { ".runp-root", "CMakeLists.txt", "Makefile", "package.json", ".git" }
local ignored_dirs = {
    [".git"] = true,
    [".hg"] = true,
    [".svn"] = true,
    [".cache"] = true,
    [".next"] = true,
    [".nuxt"] = true,
    [".output"] = true,
    [".venv"] = true,
    [".tox"] = true,
    [".turbo"] = true,
    ["__pycache__"] = true,
    ["bin"] = true,
    ["build"] = true,
    ["coverage"] = true,
    ["dist"] = true,
    ["node_modules"] = true,
    ["obj"] = true,
    ["out"] = true,
    ["target"] = true,
    ["vendor"] = true,
    ["third_party"] = true,
    ["external"] = true,
}

local cpp_extensions = {
    c = true, cc = true, cpp = true, cxx = true,
    h = true, hh = true, hpp = true, hxx = true, inl = true,
}
local prettier_extensions = {
    css = true, html = true, js = true, jsx = true,
    json = true, jsonc = true, less = true, md = true,
    mjs = true, cjs = true, scss = true, ts = true,
    tsx = true, vue = true, yaml = true, yml = true,
}

local clang_style = table.concat({
    "BasedOnStyle: LLVM",
    "IndentWidth: 4",
    "TabWidth: 4",
    "UseTab: Never",
    "ColumnLimit: 0",
    "SortIncludes: Never",
    "AllowShortBlocksOnASingleLine: Never",
    "AllowShortFunctionsOnASingleLine: None",
    "AllowShortIfStatementsOnASingleLine: Never",
    "AllowShortLoopsOnASingleLine: false",
}, ", ")

local function ignored(relative_path)
    for part in relative_path:gmatch("[^/\\]+") do
        if ignored_dirs[part:lower()] then
            return true
        end
    end
    return false
end

local function kind(relative_path)
    local extension = relative_path:match("%.([^./\\]+)$")
    extension = extension and extension:lower()
    if cpp_extensions[extension] then
        return "cpp"
    end
    if prettier_extensions[extension] then
        return "prettier"
    end
end

local function project_root()
    local name = vim.api.nvim_buf_get_name(0)
    local start = name ~= "" and name or vim.fn.getcwd()
    return vim.fs.normalize(vim.fs.root(start, root_markers) or vim.fn.getcwd())
end

local function project_files(root)
    local files = {}
    local seen = {}
    local function add(relative_path)
        if ignored(relative_path) or not kind(relative_path) then
            return
        end
        local path = vim.fs.joinpath(root, relative_path)
        if not seen[path] and uv.fs_lstat(path) and uv.fs_lstat(path).type == "file" then
            seen[path] = true
            files[#files + 1] = path
        end
    end

    local git = vim.system({ "git", "-C", root, "ls-files", "--cached", "--others", "--exclude-standard", "-z" },
        { text = false }):wait()
    if git.code == 0 then
        for relative_path in git.stdout:gmatch("[^%z]+") do
            add(relative_path)
        end
    else
        local function walk(directory, prefix)
            for name, entry_type in vim.fs.dir(directory) do
                local relative_path = prefix .. name
                if not ignored(relative_path) then
                    local path = vim.fs.joinpath(directory, name)
                    if entry_type == "directory" then
                        walk(path, relative_path .. "/")
                    elseif entry_type == "file" then
                        add(relative_path)
                    end
                end
            end
        end
        walk(root, "")
    end

    table.sort(files)
    return files
end

local function reload_open_buffers(paths)
    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(bufnr) and paths[vim.api.nvim_buf_get_name(bufnr)] then
            local previous = vim.bo[bufnr].autoread
            vim.bo[bufnr].autoread = true
            vim.api.nvim_buf_call(bufnr, function()
                vim.cmd("silent checktime")
            end)
            vim.bo[bufnr].autoread = previous
        end
    end
end

function M.run()
    local root = project_root()
    local ok, write_error = pcall(vim.cmd, "wall")
    if not ok then
        vim.notify("wp: could not save open buffers: " .. tostring(write_error), vim.log.levels.ERROR)
        return
    end

    local files = project_files(root)
    local clang = vim.fn.exepath("clang-format")
    local prettier = vim.fn.exepath("prettier")
    local node = vim.fn.exepath("node")
    local formatted = 0
    local skipped = {}
    local failures = {}
    local touched = {}

    for _, path in ipairs(files) do
        local formatter = kind(path)
        local command
        if formatter == "cpp" and clang ~= "" then
            command = { clang, "-i", "--style={" .. clang_style .. "}", path }
        elseif formatter == "prettier" and prettier ~= "" and node ~= "" then
            command = { prettier, "--write", "--tab-width", "4", "--no-use-tabs", "--print-width", "120", path }
        else
            skipped[formatter] = (skipped[formatter] or 0) + 1
        end

        if command then
            local result = vim.system(command, { cwd = root, text = true }):wait()
            if result.code == 0 then
                formatted = formatted + 1
                touched[path] = true
            else
                failures[#failures + 1] = vim.fn.fnamemodify(path, ":.") .. ": "
                    .. vim.trim(result.stderr or "formatter failed")
            end
        end
    end

    reload_open_buffers(touched)
    local summary = ("wp: formatted %d project file(s) with 4-space indentation"):format(formatted)
    if skipped.cpp then
        summary = summary .. ("; skipped %d C/C++ file(s): install clang-format"):format(skipped.cpp)
    end
    if skipped.prettier then
        summary = summary .. ("; skipped %d web file(s): install Node.js and Prettier"):format(skipped.prettier)
    end
    if #failures > 0 then
        summary = summary .. ("; %d failed (first: %s)"):format(#failures, failures[1])
    end
    vim.notify(summary, #failures > 0 and vim.log.levels.ERROR or vim.log.levels.INFO)
end

return M
