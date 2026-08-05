# Neovim configuration

The runtime is organized by responsibility:

- `init.lua` loads the configuration namespace.
- `lua/n/core/` contains editor options and keymaps.
- `lua/n/plugins/init.lua` declares plugins with Packer.
- `lua/n/plugins/config/` contains one setup module per plugin or concern.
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
