# Neovim configuration

The runtime is organized by responsibility:

- `init.lua` loads the configuration namespace.
- `lua/n/core/` contains editor options and keymaps.
- `lua/n/plugins/init.lua` declares plugins with Packer.
- `lua/n/plugins/config/` contains one setup module per plugin or concern.
- `react-kit.nvim/` is the reusable React/TypeScript/Tailwind development plugin.
- `lua/n/tools/` contains the Coding Timer and RunP implementations.
- `plugin/` contains Neovim autoload entry points and Packer's generated loader.
- `docs/` contains usage notes and inactive archived configuration.

## Interface

The UI uses Catppuccin Mocha with Bufferline, Lualine, Neo-tree, Alpha,
Which-key, and selected Snacks components. Snacks provides the picker,
notifications, input dialogs, and status column without
replacing the existing dashboard or file explorer.

Useful UI mappings:

- `<leader>pp` opens the smart picker.
- `<leader>pf`, `<leader>pg`, and `<leader>pb` find files, text, and buffers.
- `<leader>pr`, `<leader>ph`, and `<leader>pk` search recent files, help, and keymaps.
- `<leader>nh` shows notification history.
- `[b`, `]b`, `<leader>bp`, and `<leader>bd` navigate, pick, and safely delete buffers.

Run `:PackerCompile` after changing plugin declarations or their config module paths.

## LaTeX notes

Start with `nvim lat notes.tex`. `<Space>ll` runs VimTeX's normal, continuously
compiled PDF. `<Space>lv` opens the browser preview and starts a separate
screen build in Neovim's cache. The screen build inputs the original source
with an 8.5 × 36 inch page, 0.65 inch side margins, 0.55 inch top and bottom
margins, and no page numbers. It refreshes on source changes, opens at fit
width, and keeps SyncTeX navigation. The note source and its normal PDF build
are unchanged. `<Space>lk` stops VimTeX's normal compiler; the screen compiler
stops when Neovim exits.

## React development

[`react-kit.nvim`](react-kit.nvim/README.md) owns React, JSX/TSX, TypeScript,
Tailwind CSS, completion, snippets, LSP colors, tag editing, and Prettier. Use
`:checkhealth react-kit` to check its dependencies and language servers.
