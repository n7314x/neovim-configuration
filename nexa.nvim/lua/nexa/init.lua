local M = {}

---Override only Nexa groups, using nvim_set_hl. No global theme changes.
---@param opts? {colors?: table<string, string>}
function M.setup(opts)
  opts = opts or {}
  local palette = vim.fn["nexa#palette"]()
  for category, color in pairs(opts.colors or {}) do
    assert(palette[category], "Unknown Nexa color category: " .. category)
    assert(type(color) == "string" and color:match("^#%x%x%x%x%x%x$"),
      "Nexa colors must use #RRGGBB: " .. category)
    palette[category] = color
  end

  local function apply()
    for name, spec in pairs(vim.fn["nexa#groups"]()) do
      vim.api.nvim_set_hl(0, name, { fg = palette[spec[1]], ctermfg = spec[3] })
    end
    vim.api.nvim_set_hl(0, "nexaNormal", {
      fg = palette.text, bg = palette.background, ctermfg = 253, ctermbg = 234,
    })
  end

  local group = vim.api.nvim_create_augroup("nexa_lua_colors", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = apply })
  apply()
end

return M
