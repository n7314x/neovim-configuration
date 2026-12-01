local function run()
  vim.opt.runtimepath:prepend(assert(vim.env.NEXA_EDITOR_RUNTIME))
  vim.cmd("runtime plugin/nexa.vim")
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  local keyword = vim.api.nvim_get_hl(0, { name = "Keyword", link = false })
  local nexa = require("nexa")
  local expected_palette = {
    keywords = "#FF79C6", functions = "#62D6FF", types = "#FFD479",
    strings = "#A8F58D", numbers = "#FFAD79", components = "#C9A7FF",
    state = "#F43F5E", operators = "#7CEAD9", comments = "#A1ACBF",
    text = "#DDE6F3", background = "#151923",
  }
  assert(vim.deep_equal(expected_palette, vim.fn["nexa#palette"]()), "Only the state palette changes")
  nexa.setup({ colors = { functions = "#00CCFF" } })
  for _, name in ipairs({ "nexaStateKeyword", "nexaStateName", "nexaEventAttribute" }) do
    local highlight = vim.api.nvim_get_hl(0, { name = name })
    assert(highlight.fg == 0xF43F5E and not highlight.bold, name .. " uses regular Nexa Crimson")
  end
  assert(vim.api.nvim_get_hl(0, { name = "nexaFunction" }).fg == 0x00CCFF)
  assert(vim.api.nvim_get_hl(0, { name = "nexaType" }).fg == 0xFFD479)
  assert(vim.deep_equal(normal, vim.api.nvim_get_hl(0, { name = "Normal", link = false })))
  assert(vim.deep_equal(keyword, vim.api.nvim_get_hl(0, { name = "Keyword", link = false })))
  vim.cmd("colorscheme default")
  assert(vim.api.nvim_get_hl(0, { name = "nexaFunctionCall" }).fg == 0x00CCFF)
  assert(vim.api.nvim_get_hl(0, { name = "nexaStateName" }).fg == 0xF43F5E)
  nexa.setup({ colors = { state = "#FF9999" } })
  assert(vim.api.nvim_get_hl(0, { name = "nexaFunction" }).fg == 0x62D6FF)
  assert(vim.api.nvim_get_hl(0, { name = "nexaStateName" }).fg == 0xFF9999)
  assert(#vim.api.nvim_get_autocmds({ group = "nexa_lua_colors" }) == 1)
  assert(not pcall(nexa.setup, { colors = { typo = "#FFFFFF" } }))
  assert(not pcall(nexa.setup, { colors = { strings = "wrong" } }))
  nexa.setup()

  vim.cmd("filetype plugin on")
  vim.cmd("syntax enable")
  vim.cmd("enew")
  vim.bo.filetype = "nexa"
  assert(vim.bo.syntax == "nexa")
  local bridge = require("nexa.treesitter")
  local generic = vim.api.nvim_get_hl(0, { name = "@function", link = false })
  bridge.setup()
  local started, reason = bridge.start()
  assert(not started and reason:match("unavailable"))
  assert(vim.bo.syntax == "nexa", "Missing parser must preserve Vim syntax")
  assert(vim.deep_equal(generic, vim.api.nvim_get_hl(0, { name = "@function", link = false })))
  assert(vim.api.nvim_get_hl(0, { name = "@function.nexa", link = false }).fg == 0x62D6FF)
  assert(vim.api.nvim_get_hl(0, { name = "@nexa.state.nexa", link = false }).fg == 0xF43F5E)
  vim.cmd("colorscheme default")
  assert(vim.api.nvim_get_hl(0, { name = "@nexa.state.nexa", link = false }).fg == 0xF43F5E)

  -- Exercise the future handover without pretending to have a real Nexa parser.
  local get_parser, get_query, start = vim.treesitter.get_parser, vim.treesitter.query.get, vim.treesitter.start
  local ok_bridge, bridge_error = pcall(function()
    vim.treesitter.get_parser = function() return {} end
    vim.treesitter.query.get = function() return nil end
    assert(not bridge.start(), "Parser without highlights must preserve fallback")
    assert(vim.bo.syntax == "nexa")
    vim.treesitter.query.get = function() error("invalid query") end
    assert(not bridge.start(), "Invalid queries must preserve fallback")
    vim.treesitter.query.get = function() return {} end
    vim.treesitter.start = function() error("could not attach") end
    assert(not bridge.start(), "Failed attachment must preserve fallback")
    assert(vim.bo.syntax == "nexa")
    local attached = false
    vim.treesitter.start = function(bufnr, language)
      assert(bufnr == vim.api.nvim_get_current_buf() and language == "nexa")
      attached = true
    end
    assert(bridge.start() and attached)
    assert(vim.bo.syntax == "", "Successful attachment disables the regex layer")
  end)
  vim.treesitter.get_parser, vim.treesitter.query.get, vim.treesitter.start = get_parser, get_query, start
  assert(ok_bridge, bridge_error)
  vim.bo.filetype = "javascript"
  assert(not bridge.start(), "Bridge must ignore other languages")
end

local ok, err = pcall(run)
vim.fn.writefile(ok and {} or { tostring(err) }, vim.env.NEXA_EDITOR_RESULTS)
vim.cmd(ok and "qa!" or "cquit")
