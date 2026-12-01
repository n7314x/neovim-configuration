# Nexa Spectrum for Neovim

This is the active Nexa integration for the existing Neovim configuration at
`~/.config/nvim`. `init.lua` loads `n`, and lazy.nvim imports
`lua/n/specs/nexa.lua` alongside the other `n.specs` modules. The spec loads this
local `nexa.nvim/` directory at startup and calls `require("nexa").setup()`.
Nothing is loaded from the Nexa compiler repository.

`.nexa` files automatically use `filetype=nexa`, `syntax=nexa`, and the Nexa
Spectrum palette. Tokyo Night (`tokyonight-night`) remains the global theme.
Only `nexa*` highlight groups are assigned by the active integration. Colors
are reapplied on `ColorScheme` events. The existing `termguicolors=true` option
provides exact RGB colors; approximate 256-color entries are also included.

## Files

- `ftdetect/nexa.vim`: detection on opening or creating `.nexa` files.
- `syntax/nexa.vim`: Nexa 0.5 declarations, annotations, expressions, nested
  comments, components, templates, and interpolation.
- `autoload/nexa.vim`: shared Spectrum palette and Nexa highlight groups.
- `plugin/nexa.vim`: palette restoration after colorscheme changes.
- `ftplugin/nexa.vim`: buffer-local comments and `.nexa` filename completion.
- `lua/nexa/init.lua`: optional color overrides, applied by the local lazy spec.
- `lua/nexa/treesitter.lua`: optional future bridge; currently not enabled.
- `tests/`: isolated syntax/color tests and an installed-configuration check.

## Palette

| Category | Color |
| --- | --- |
| Keywords | `#FF79C6` |
| Functions | `#62D6FF` |
| Types and attributes | `#FFD479` |
| Strings | `#A8F58D` |
| Numbers | `#FFAD79` |
| Components | `#C9A7FF` |
| State declarations and event bindings (Nexa Crimson) | `#F43F5E` |
| Operators | `#7CEAD9` |
| Comments | `#A1ACBF` |
| Default Nexa text | `#DDE6F3` |

Crimson uses regular weight. The suggested `#151923` background exists as
`nexaNormal` but is not applied; the existing colorscheme controls the editor
background. No generic `Normal`, `Keyword`, `Function`, or Tree-sitter captures
are changed.

## Verification

Restart Neovim and open either compiler example:

```sh
nvim ~/coding/languages/nexa/examples/control-flow.nexa
nvim ~/coding/languages/nexa/examples/counter.nexa
```

In a Nexa buffer, `:set filetype? syntax?` should report `nexa` for both.
`:echo b:current_syntax` should return `nexa`.
`:verbose highlight nexaStateName` should show `#F43F5E`.
`:scriptnames` shows the installed `nexa.nvim/` runtime files.

Run the isolated suite (Neovim and Vim) and compiler-check its fixture/examples:

```sh
python3 ~/.config/nvim/nexa.nvim/tests/run.py \
  --compiler ~/coding/languages/nexa/build/nexa \
  --examples ~/coding/languages/nexa/examples
```

Check the actual existing configuration, automatic file loading, exact palette,
Tokyo Night reloads, and the two examples:

```sh
nvim --headless -i NONE -n \
  ~/coding/languages/nexa/examples/control-flow.nexa \
  -S ~/.config/nvim/nexa.nvim/tests/installed.lua
```

Run this command again to verify another fresh startup. Set
`NEXA_COMPILER_ROOT` if checking examples in a different compiler checkout.

## Customization and limits

Set `opts.colors` in `lua/n/specs/nexa.lua` to override any palette category
(`keywords`, `functions`, `types`, `strings`, `numbers`, `components`, `state`,
`operators`, `comments`, `text`, `background`). Values must use `#RRGGBB`.
Overrides persist through colorscheme changes. No background is applied
unless a user explicitly maps `Normal:nexaNormal` in a window.

This highlighter follows the implemented compiler syntax, not semantic
analysis. State declarations and `on:event` bindings use Crimson; state
references remain ordinary identifiers. Uppercase identifiers are component
hints. Incomplete comments or template regions may extend to EOF until repaired.
The existing large-file mode can intentionally disable highlighting.

There is no installed Nexa Tree-sitter parser or highlight query, and the
compiler repository contains no grammar. Keep Nexa out of automatic parser
installation lists and do not map it to TSX/TypeScript. The current Vim syntax
fallback is the working highlighter. See the [future Tree-sitter contract](docs/tree-sitter.md)
before enabling the optional bridge with a real parser and valid query.
