# Future Nexa Tree-sitter integration

There is no installed Nexa Tree-sitter grammar or generated parser; none is shipped in the compiler repository.
The compiler's C++ recursive-descent parser cannot be loaded as a Tree-sitter
parser. Neovim currently uses the working Vim syntax integration.

The opt-in [Lua bridge](../lua/nexa/treesitter.lua) is ready to register a
future `nexa` parser, attach it to Nexa buffers, and supply Spectrum capture
colors. It requires both the parser and a valid `queries/nexa/highlights.scm`.
Missing either leaves Vim syntax active. No parser download occurs, and no
TypeScript, JavaScript, or TSX parser is substituted.

## Grammar contract

Use these sources in `~/coding/languages/nexa` as the authority, in order:

1. `src/lexer.cpp`, including `scan_view`, `scan_tag`,
   `scan_interpolation`, nested block comments, number rules, and escapes.
2. `src/parser.cpp` for statement termination,
   precedence, declarations, primitive/array annotations, and template structure.
3. `src/semantic.cpp` and the
   language specification (`docs/language-spec.md`) for supported constructs.

Implement lexical template context only after `view {`. Literal template text
must not tokenize keywords, numbers, strings, or comments. Interpolation braces
must balance nested object literals while ignoring braces in strings/comments.
`<` and `>` inside bindings remain comparison operators; quoted attributes and
`on:event={handler}` have their own contexts. Comments may appear between tokens,
including `view` and its opening brace. Native void elements and component tags
do not follow identical closing rules.

The language is newline sensitive; unrestricted whitespace extras will not
model statement termination correctly. Determine whether an external scanner
is needed for newline/template contexts and arbitrary comment nesting. Preserve
error recovery so unfinished strings, functions, bindings, and tags remain
editable. Single quotes, backticks, HTML comments, arrow functions, explicit
exports, generics, unions, decorators, and async statements are not implemented;
`async` and `type` are reserved words only.

## Capture contract

Future queries should use standard captures for the existing constructs:

| Capture | Nexa color category |
| --- | --- |
| `@keyword`, `@keyword.function`, `@keyword.import`, `@keyword.return` | Keywords |
| `@function`, `@function.call` | Functions |
| `@type`, `@type.builtin` | Types |
| `@string`, `@string.escape` | Strings |
| `@number`, `@number.float` | Numbers |
| `@boolean`, `@constant.builtin` | Boolean/null literals |
| `@operator` | Operators |
| `@comment` | Comments |
| `@variable`, `@variable.parameter`, `@property` | Neutral text |
| `@punctuation.delimiter`, `@punctuation.bracket` | Neutral punctuation |
| `@punctuation.special` | Binding delimiters |
| `@tag`, `@nexa.component` | Components |
| `@tag.builtin` | Native template tags |
| `@tag.attribute` | Attributes |
| `@nexa.state`, `@nexa.event` | State declarations / event bindings: Nexa Crimson (`#F43F5E`) |

The bridge links **only** language-specific groups such as `@function.nexa`
and `@nexa.state.nexa`. It leaves generic captures and other languages untouched.
There is deliberately no speculative `.scm` file referencing nonexistent nodes:
write and validate the queries against the eventual grammar's `node-types.json`.

## Activation and acceptance checks

Once an actual parser and highlight query are installed on Neovim's runtime path:

```lua
require("nexa.treesitter").setup()
```

For diagnostics, `require("nexa.treesitter").start()` returns success or
`false, reason`. If installing a parser while a file is open, call it again.
Stop Tree-sitter and restore regex highlighting manually with:

```vim
:lua vim.treesitter.stop()
:setlocal syntax=nexa
```

Before shipping a grammar, add and run Tree-sitter corpus tests for the current
repository examples, the [Spectrum fixture](../tests/spectrum.nexa), and
the malformed cases in [the syntax suite](../tests/syntax.vim). Check
incremental edits, nested objects/comments, multiline parameters/types, literal
template text, event bindings, and closing-delimiter recovery. Use `:Inspect`
and `:InspectTree` to verify real captures. Keep the Vim fallback while extending
keywords, annotations (eventually generics/unions), async functions, imports,
exports, JSX-like templates, or decorators **after compiler support lands**.
