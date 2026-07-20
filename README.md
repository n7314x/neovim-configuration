# Neovim configuration

The runtime is organized by responsibility:

- `init.lua` loads the configuration namespace.
- `lua/n/core/` contains editor options and keymaps.
- `lua/n/plugins/init.lua` declares plugins with Packer.
- `lua/n/plugins/config/` contains one setup module per plugin or concern.
- `lua/n/tools/` contains the Coding Timer and RunP implementations.
- `plugin/` contains Neovim autoload entry points and Packer's generated loader.
- `docs/` contains usage notes and inactive archived configuration.

Run `:PackerCompile` after changing plugin declarations or their config module paths.
