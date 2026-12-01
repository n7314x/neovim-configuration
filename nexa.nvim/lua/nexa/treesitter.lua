-- Optional future bridge. This does not install a parser or assume AST nodes.
local M = {}

local captures = {
  keyword = "nexaKeyword",
  ["keyword.function"] = "nexaFunctionKeyword",
  ["keyword.import"] = "nexaKeyword",
  ["keyword.return"] = "nexaKeyword",
  ["function"] = "nexaFunction",
  ["function.call"] = "nexaFunctionCall",
  type = "nexaType",
  ["type.builtin"] = "nexaType",
  string = "nexaString",
  ["string.escape"] = "nexaEscape",
  number = "nexaNumber",
  ["number.float"] = "nexaNumber",
  boolean = "nexaBoolean",
  ["constant.builtin"] = "nexaNull",
  operator = "nexaOperator",
  comment = "nexaComment",
  variable = "nexaIdentifier",
  ["variable.parameter"] = "nexaParameter",
  property = "nexaIdentifier",
  ["punctuation.delimiter"] = "nexaDelimiter",
  ["punctuation.bracket"] = "nexaDelimiter",
  ["punctuation.special"] = "nexaBindingDelimiter",
  tag = "nexaComponentTag",
  ["tag.builtin"] = "nexaTagName",
  ["tag.attribute"] = "nexaAttribute",
  ["nexa.component"] = "nexaComponentName",
  ["nexa.state"] = "nexaStateName",
  ["nexa.event"] = "nexaEventAttribute",
}

---Start only when BOTH a real Nexa parser and highlight query are available.
---Otherwise leave Vim syntax active. Returns a reason for manual inspection.
function M.start(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_loaded(bufnr) or vim.bo[bufnr].filetype ~= "nexa" then
    return false, "Not a loaded Nexa buffer"
  end
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, "nexa")
  if not ok or not parser then
    return false, "Nexa parser unavailable; using Vim syntax"
  end
  local query_ok, query = pcall(vim.treesitter.query.get, "nexa", "highlights")
  if not query_ok or not query then
    return false, "Nexa highlight query unavailable; using Vim syntax"
  end
  local started, err = pcall(vim.treesitter.start, bufnr, "nexa")
  if not started then
    return false, tostring(err)
  end
  -- Disable the regex layer only after Tree-sitter successfully starts.
  vim.bo[bufnr].syntax = ""
  return true
end

function M.setup()
  vim.treesitter.language.register("nexa", "nexa")
  local function colors()
    vim.fn["nexa#highlight"]()
    for capture, target in pairs(captures) do
      -- Language suffix is essential: never modify generic @keyword, etc.
      vim.api.nvim_set_hl(0, "@" .. capture .. ".nexa", { link = target, default = true })
    end
  end
  local group = vim.api.nvim_create_augroup("nexa_treesitter", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group, pattern = "nexa", callback = function(event)
      -- Let the standard FileType/Syntax handlers finish before choosing a layer.
      vim.schedule(function() M.start(event.buf) end)
    end,
  })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = colors })
  colors()
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    M.start(bufnr)
  end
end

return M
