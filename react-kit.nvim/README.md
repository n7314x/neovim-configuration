# react-kit.nvim

A focused React, TypeScript, JSX/TSX, and Tailwind CSS development kit for
Neovim 0.12+. It uses `vim.lsp.config()` and `vim.lsp.enable()` directly.

## Features

- TypeScript/JavaScript diagnostics, completion, React prop completion, auto
  imports, navigation, rename, code actions, signature help, and inlay hints
- Tailwind CSS 3/4 completion, diagnostics, hover details, and color decorators
- CSS validation and native LSP color previews for hex, RGB, and related values
- Tree-sitter highlighting for JavaScript, TypeScript, JSX, and TSX
- automatic JSX/HTML tag closing and paired-tag renaming
- React snippets through Blink and `friendly-snippets`
- Prettier/Prettierd formatting and format on save
- buffer-local React keymaps, commands, health checks, and highlight overrides
- one-command Vite dev server and live browser preview in a Kitty pane

## Dependencies

- `neovim/nvim-lspconfig`
- `mason-org/mason.nvim` and `mason-org/mason-lspconfig.nvim`
- `saghen/blink.cmp` and `rafamadriz/friendly-snippets`
- `nvim-treesitter/nvim-treesitter`
- `windwp/nvim-ts-autotag`
- `stevearc/conform.nvim`

The containing Neovim configuration declares these with lazy.nvim and enables
Tree-sitter highlighting separately. A standalone installation can use any
plugin manager as long as the dependencies load before
`require("react-kit").setup()`.
The Tree-sitter `main` branch needs `tree-sitter-cli` 0.26.1 or newer to
install and update parsers.

Node.js is required by the language servers and Prettier. React prop completion
also requires the project's React typings (normally installed with React's
TypeScript dependencies), and Tailwind features require Tailwind to be present
in the project.

The live preview uses npm and the project's `dev` script. Kitty and
`terminal-browser` are needed for a browser pane beside Neovim. The preview
installs missing project dependencies with `npm ci` when a lockfile exists,
then uses Vite's live updates after each save.

## Setup

```lua
require("react-kit").setup()
```

All defaults can be overridden. Set a server to `false`, a keymap to `false`, or
disable an integration without editing the plugin:

```lua
require("react-kit").setup({
  lsp = {
    document_colors = { style = "background" },
    servers = {
      emmet_language_server = false,
      tailwindcss = {
        settings = {
          tailwindCSS = {
            classFunctions = { "clsx", "cn", "cva", "tw", "tv" },
          },
        },
      },
    },
  },
  formatting = {
    format_on_save = true,
    timeout_ms = 3000,
  },
  keymaps = {
    organize_imports = "<leader>ro",
    inlay_hints = false,
  },
  highlights = {
    ReactKitComponent = { fg = "#89b4fa", bold = true },
    ReactKitProp = { fg = "#f9e2af" },
    ReactKitTag = { fg = "#cba6f7" },
    ReactKitInlayHint = { fg = "#6c7086", italic = true },
  },
  -- Set any link to false to leave that capture to the colorscheme.
  highlight_links = {
    ["@lsp.type.property.typescriptreact"] = "ReactKitProp",
  },
})
```

Tailwind v3 projects are discovered through their Tailwind/PostCSS config or
`package.json`. Tailwind v4 projects can be discovered from the project root and
their CSS entry point by the current `nvim-lspconfig` server definition.

## Keymaps

The mappings are buffer-local and are installed only for JavaScript,
JavaScript React, TypeScript, and TypeScript React buffers.

| Mapping | Action |
| --- | --- |
| `gd` / `gD` | Definition / declaration |
| `gr` | References |
| `K` | Hover documentation |
| `<C-s>` (insert) | Signature help |
| `<leader>cr` | Rename symbol |
| `<leader>ca` | Code action |
| `<leader>co` | Organize imports |
| `<leader>cf` | Format with Prettier |
| `<leader>cd` | Line diagnostics |
| `<leader>ci` | Toggle inlay hints |
| `[d` / `]d` | Previous / next diagnostic |

Commands: `:ReactKitFormat`, `:ReactKitOrganizeImports`,
`:ReactKitInlayHints`, and `:ReactKitInfo`.

For live React preview, press `<leader>rv` or run `:ReactPreview`.
`<leader>rl` / `:ReactPreviewLogs` shows server output;
`<leader>rs` / `:ReactPreviewStop` stops it. `:ReactPreviewStatus` shows its URL.

Run `:checkhealth react-kit` to verify dependencies and language-server
executables.
