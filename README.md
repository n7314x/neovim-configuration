# Neovim configuration

A performance-aware Neovim 0.12 configuration built around lazy.nvim, Snacks,
Tokyo Night, Blink completion, native LSP, and Tree-sitter.

## Structure

- `init.lua` enters the `n` namespace.
- `lua/n/core/` contains options, autocmds, keymaps, LSP behavior, lazy.nvim
  bootstrap, and large-file mode.
- `lua/n/specs/` contains lazy.nvim plugin specifications grouped by UI,
  editing, and coding.
- `lua/n/plugins/config/` contains the few plugin configurations large enough
  to deserve their own modules.
- `react-kit.nvim/` is the local React/TypeScript/Tailwind development plugin.
- `nexa.nvim/` is the local Nexa Spectrum syntax plugin, loaded by
  `lua/n/specs/nexa.lua`. It owns `.nexa` detection and Nexa-only colors,
  including Crimson `#F43F5E`, without changing Tokyo Night or other languages.
- `lua/n/tools/` and `plugin/` contain the custom project generator, runner,
  GitPilot, clipboard helper, pretty writer, and coding timer.
- `lua/n/latex/` contains the opt-in LaTeX writing environment and browser PDF
  preview.

## Interface

- Tokyo Night provides the color system.
- Snacks owns the dashboard, explorer, fuzzy picker, notifications, status
  column, scratch buffers, terminal, and Zen mode.
- Noice redesigns the command line and message UI.
- Bufferline and Lualine provide the top buffer bar and global status line.
- The top bar keeps at most four file buffers open, preserving unsaved buffers.
- Explorer shows hidden files and keeps `dist` and `build` visible, loading their
  contents only when expanded. Recursive explorer searches skip those folders.
  Dependencies, other generated output, caches, uploads, and logs stay hidden.
  Press `I` to show those paths, `/` to search, and `u` to refresh. The exclusions
  are in `lua/n/plugins/config/explorer.lua`.
  Filesystem watching keeps the tree current when files and folders change.
  Git badges, diagnostic badges, and automatic following are disabled to avoid
  extra work in large projects. `<Space>E` explicitly reveals a file.
  Expanded folders, the selected item, and scroll position are saved per working
  directory across restarts. The sidebar reopens automatically if left open.
- Which-key lists buffer mappings when explicitly opened with `<Space>?`.
- Trouble provides workspace diagnostics, symbols, references, quickfix, and
  location-list views.

Useful starting points:

- `<Space><Space>` smart project search
- `<Space>e` file explorer; `<Space>E` reveal the current file
- `<Space>ff` files; `<Space>/` live grep; `<Space>,` buffers
- `<Space>xx` workspace diagnostics; `<Space>xs` document symbols
- `<Space>tt` floating terminal; `<Space>z` Zen mode
- `<Space>rv` start a React/Vite live preview beside Neovim in Kitty
- `<Space>rl` show preview logs; `<Space>rs` stop its dev server
- `<Space>u` undo tree
- `<Space>ss` restore the current project session
- `<Space>?` show buffer-local mappings through Which-key
- `<Space>x` save all buffers and quit Neovim

Run `:Lazy` to inspect, update, profile, or restore plugins. The exact plugin
revisions are recorded in `lazy-lock.json`.

## Coding

Nexa files use `filetype=nexa` and Vim syntax highlighting automatically after
every restart. No working Nexa Tree-sitter parser or highlight query is installed,
so Nexa is intentionally absent from the Tree-sitter installation list. The
plugin lives entirely in this configuration; the compiler repository is not on
the runtime path. See [the Nexa guide](nexa.nvim/README.md) for checks and tests.

Blink supplies completion, snippets, signature help, and documentation.
React Kit owns JavaScript, TypeScript, React, Tailwind, CSS, HTML, and Emmet
language-server settings. Mason manages installed servers; use `:Mason` to
install additional ones.

Typing sends batched LSP changes (300 ms); reference highlighting runs only
after a pause in normal mode. Inlay hints and document color decorations start
disabled; `<Space>ci` toggles hints. TypeScript skips dependency-wide package
auto-import indexing and uses one server process. Tailwind skips build output,
dependencies, uploads, and logs. Snacks supplies indent scopes without a second
indent plugin.

- `gd`, `gD`, `gy`, `gi`, `gr` navigate code.
- `K` shows hover documentation.
- `<Space>ca` runs code actions; `<Space>cr` renames.
- `<Space>cf` formats through Conform.
- `[d` and `]d` navigate diagnostics.
- `[h` and `]h` navigate Git hunks.
- `<Space>ghp` previews a hunk; `<Space>ghs` stages it.

### React live preview

Open Kitty, start Neovim in a React project, and press `<Space>rv` (or run
`:ReactPreview`). React Kit finds the nearest `package.json` with a `dev`
script, installs dependencies on first use if needed, starts the dev server,
and opens the page in a Kitty pane to the right. The code stays in Neovim.
Vite updates the page when you save a file; there is no separate build step.
Use `:ReactPreviewLogs`, `:ReactPreviewStatus`, and `:ReactPreviewStop` to
inspect or stop the server. Leaving Neovim also stops its dev servers.

The pane needs Kitty and `terminal-browser`. Outside Kitty, the same command
opens the page in the ChromeOS browser.

## Large files

Large-file mode activates for files over 1 MiB, over 20,000 lines, or with an
individual line over 20,000 bytes. It disables syntax parsing, Tree-sitter,
LSP, diagnostics, completion, autopairs, autotag, Git signs, persistent
undo, and expensive window decorations only for that buffer. Normal settings
are restored when leaving it.

JavaScript package lockfiles and minified JavaScript/CSS also use this mode,
even below the size cutoff. Indent guides and scope tracking are disabled too.

Use `:LargeFileInfo` to see the current state and thresholds. The cutoffs live
at the top of `lua/n/core/large_file.lua`.

## Custom tools

- `:RunP` and related commands run project code.
- `:ProjectStart` creates a C++ project.
- `:GitShip` / `:GS` opens the custom Git workflow.
- `:CodingStats week` shows coding statistics.
- `:CopyHealth` inspects clipboard integration.
- `:Wp` saves and formats project source files with four spaces.

## LaTeX mode

Start with `nvim lat notes.tex`. This opt-in mode loads VimTeX and LuaSnip,
configures TexLab, starts continuous compilation, and enables the custom math
snippets.

- `<Space>ll` compile/watch
- `<Space>lv` browser PDF preview and forward search
- `<Space>lk` stop compilation
- `<Space>le` compiler errors
- `<Space>lc` clean build files
- `<Space>lt` table of contents

## Recovery

The pre-overhaul configuration is stored outside this repository at:

`/home/hellsquiet94/.config/nvim-backup-20261018-complete-overhaul`
