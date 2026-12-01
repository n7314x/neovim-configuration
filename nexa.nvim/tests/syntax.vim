set nocompatible
set nomore
execute 'set runtimepath^=' . fnameescape($NEXA_EDITOR_RUNTIME)
runtime plugin/nexa.vim
filetype plugin on
syntax enable

function! s:Group(line, column) abort
  return synIDattr(synID(a:line, a:column, 1), 'name')
endfunction

function! s:Expect(line, token, group) abort
  let row = index(getline(1, '$'), a:line) + 1
  call assert_true(row > 0, 'Missing test line: ' . a:line)
  let column = stridx(a:line, a:token) + 1
  call assert_true(column > 0, 'Missing token: ' . a:token)
  call assert_equal(a:group, s:Group(row, column), a:token . ' in ' . a:line)
endfunction

execute 'edit ' . fnameescape($NEXA_EDITOR_RUNTIME . '/tests/spectrum.nexa')
call assert_equal('nexa', &filetype)
call assert_equal('nexa', &syntax)
call assert_equal('nexa', b:current_syntax)
call assert_equal('// %s', &l:commentstring)
call assert_match('\.nexa', &l:suffixesadd)

call s:Expect('use { mount, unmount } from "nexa/ui"', 'use', 'nexaKeyword')
call s:Expect('use { mount, unmount } from "nexa/ui"', 'from', 'nexaKeyword')
call s:Expect('use { mount, unmount } from "nexa/ui"', 'nexa/ui', 'nexaString')
call s:Expect('// fn fake() component Fake state fake = "not code"', 'fn', 'nexaLineComment')
call s:Expect('   /* nested comment */', 'nested', 'nexaComment')
call s:Expect('   still a comment: view { <Fake /> }', 'view', 'nexaComment')
call s:Expect('let title: string = "Nexa Spectrum: fn state /* text */ // text"', 'let', 'nexaDeclaration')
call s:Expect('let title: string = "Nexa Spectrum: fn state /* text */ // text"', 'title', 'nexaVariable')
call s:Expect('let title: string = "Nexa Spectrum: fn state /* text */ // text"', 'string', 'nexaType')
call s:Expect('let title: string = "Nexa Spectrum: fn state /* text */ // text"', 'fn state', 'nexaString')
call s:Expect('let escaped = "quote: \" slash: \\ newline: \n tab: \t return: \r"', '\"', 'nexaEscape')
call s:Expect('let string = 7', 'string', 'nexaVariable')
call s:Expect('let record = {label: title, value: string, "data-id": 2}', 'title', 'nexaIdentifier')
call s:Expect('let record = {label: title, value: string, "data-id": 2}', 'string', 'nexaIdentifier')
call s:Expect('let values: int[][] = [[1, 2], [3]]', 'int', 'nexaType')
call s:Expect('let values: int[][] = [[1, 2], [3]]', '[][]', 'nexaTypeArray')
call s:Expect('var total: float = 1.5e-2', '1.5e-2', 'nexaNumber')
call s:Expect('let ratio: number = 2E3', 'number', 'nexaType')
call s:Expect('let ratio: number = 2E3', '2E3', 'nexaNumber')
call s:Expect('let ready: bool = true', 'bool', 'nexaType')
call s:Expect('let ready: bool = true', 'true', 'nexaBoolean')
call s:Expect('let visible: boolean = false', 'boolean', 'nexaType')
call s:Expect('let visible: boolean = false', 'false', 'nexaBoolean')
call s:Expect('let empty = null', 'null', 'nexaNull')
call s:Expect('fn greet(person: string) -> string {', 'greet', 'nexaFunction')
call s:Expect('fn greet(person: string) -> string {', 'person', 'nexaParameter')
call s:Expect('fn greet(person: string) -> string {', '->', 'nexaReturnArrow')
let row = index(getline(1, '$'), 'fn greet(person: string) -> string {') + 1
call assert_equal('nexaType', s:Group(row, strridx(getline(row), 'string') + 1))
call s:Expect('fn first(items: int[][]) -> int[] {', '[][]', 'nexaTypeArray')
call s:Expect('fn log() -> void {', 'void', 'nexaType')
call s:Expect('    return "Hello, " + person', 'return', 'nexaKeyword')
call s:Expect('    print(greet(title), record.label, first(values)[0])', 'print', 'nexaFunctionCall')
call s:Expect('    print(greet(title), record.label, first(values)[0])', 'greet', 'nexaFunctionCall')
call s:Expect('each value in values[0] {', 'each', 'nexaKeyword')
call s:Expect('each value in values[0] {', 'in', 'nexaKeyword')
call s:Expect('while total < 10 {', 'while', 'nexaKeyword')
call s:Expect('while total < 10 {', '<', 'nexaOperator')
call s:Expect('when ready && !visible || empty == null {', 'when', 'nexaKeyword')
for token in ['&&', '!', '||', '==']
  call s:Expect('when ready && !visible || empty == null {', token, 'nexaOperator')
endfor
call s:Expect('} otherwise when ratio != 0 {', 'otherwise', 'nexaKeyword')
call s:Expect('} otherwise when ratio != 0 {', '!=', 'nexaOperator')
for line in ['    total += value', '    total *= 2', '    total -= 1', '    total /= 2']
  call s:Expect(line, matchstr(line, '[+*/-]='), 'nexaOperator')
endfor
for token in ['+', '-', '*', '/', '%']
  call s:Expect('let arithmetic = (2 + 3 - 1) * 4 / 2 % 3', token, 'nexaOperator')
endfor
for token in ['<=', '>=', '>']
  call s:Expect('let ordered = 1 <= 2 && 3 >= 2 && 3 > 1', token, 'nexaOperator')
endfor
call s:Expect('component Spectrum {', 'component', 'nexaComponentKeyword')
call s:Expect('component Spectrum {', 'Spectrum', 'nexaComponentName')
call s:Expect('    state count: int = 0', 'state', 'nexaStateKeyword')
call s:Expect('    state count: int = 0', 'count', 'nexaStateName')
call s:Expect('    state count: int = 0', 'int', 'nexaType')
call s:Expect('    view /* comment { /* nested */ } */ {', 'view', 'nexaViewKeyword')
call s:Expect('    view /* comment { /* nested */ } */ {', 'comment', 'nexaTemplateGapComment')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', '<', 'nexaTagDelimiter')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', 'main', 'nexaTagName')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', 'class', 'nexaAttribute')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', 'spectrum', 'nexaString')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', 'data-count', 'nexaAttribute')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', 'doubled', 'nexaFunctionCall')
call s:Expect('        <main class="spectrum" data-count={doubled()} hidden={false}>', 'false', 'nexaBoolean')
call s:Expect('            <Badge />', 'Badge', 'nexaComponentTag')
call s:Expect('            <custom-element data-id="nexa" disabled />', 'custom-element', 'nexaTagName')
call s:Expect('            <custom-element data-id="nexa" disabled />', 'disabled', 'nexaAttribute')
call s:Expect('            <input type="text" value={label} />', 'type', 'nexaAttribute')
call s:Expect('            <input type="text" value={label} />', 'label', 'nexaIdentifier')
for token in ['fn', 'state', '42', '// literal', '/* literal */', 'quoted text']
  call s:Expect('            <p>fn state 42 // literal /* literal */ "quoted text"</p>', token, 'nexaTemplate')
endfor
call s:Expect('            <p>{ {nested: {value: count}}.nested.value } {count < 4 && count >= 0}</p>', 'nested', 'nexaIdentifier')
call s:Expect('            <p>{ {nested: {value: count}}.nested.value } {count < 4 && count >= 0}</p>', 'count', 'nexaIdentifier')
call s:Expect('            <p>{ {nested: {value: count}}.nested.value } {count < 4 && count >= 0}</p>', '>=', 'nexaOperator')
call s:Expect('            <p>{"state fn /* */ } < > \""}</p>', 'state', 'nexaString')
call s:Expect('            <p>{count /* } nested /* { */ still comment */ + 1}</p>', 'still comment', 'nexaComment')
call s:Expect('            <button on:click={increment}>Count: {count}; doubled: {doubled()}</button>', 'on:click', 'nexaEventAttribute')
call s:Expect('            <button on:click={increment}>Count: {count}; doubled: {doubled()}</button>', 'increment', 'nexaIdentifier')
call s:Expect('            <button on:click={increment}>Count: {count}; doubled: {doubled()}</button>', 'Count:', 'nexaTemplate')
call s:Expect('mount(Spectrum, "#root")', 'mount', 'nexaFunctionCall')
call s:Expect('mount(Spectrum, "#root")', 'Spectrum', 'nexaComponent')

" All palette groups have the exact RGB foreground, without touching Normal.
let normal = execute('highlight Normal')
call assert_equal('#F43F5E', nexa#palette().state, 'Nexa Crimson')
for [name, spec] in items(nexa#groups())
  call assert_equal(tolower(nexa#palette()[spec[0]]), tolower(synIDattr(hlID(name), 'fg#', 'gui')), name)
  if spec[0] ==# 'state'
    call assert_equal('203', synIDattr(hlID(name), 'fg', 'cterm'), name)
    call assert_equal('', synIDattr(hlID(name), 'bold', 'gui'), name)
  endif
endfor
colorscheme default
call assert_equal(normal, execute('highlight Normal'))
call assert_equal('#ff79c6', tolower(synIDattr(hlID('nexaKeyword'), 'fg#', 'gui')))
call assert_equal('#f43f5e', tolower(synIDattr(hlID('nexaStateName'), 'fg#', 'gui')))

" Comments between declaration tokens retain the following token's context.
enew!
call setline(1, ['fn /* fn */ example /* () */ (x /* : */ : /* type */ int) /* result */ -> /* type */ int { return x }',
      \ 'state // gap', ' count: int = 0', 'let /* /* nested */ */ answer: int = 1',
      \ 'component /* name */ Example { view // gap', ' { <p>state fn // text</p> } }'])
setfiletype nexa
call s:Expect(getline(1), 'example', 'nexaFunction')
call s:Expect(getline(1), 'x /*', 'nexaParameter')
call s:Expect(getline(1), 'int)', 'nexaType')
call s:Expect(getline(1), 'int {', 'nexaType')
call s:Expect(getline(3), 'count', 'nexaStateName')
call s:Expect(getline(4), 'answer', 'nexaVariable')
call s:Expect(getline(5), 'Example', 'nexaComponentName')
call s:Expect(getline(6), 'state', 'nexaTemplate')

" Multiline annotations/parameters and identifiers that resemble type names.
enew!
call setline(1, ['fn multiline(', '  string:', '  string,', '  xs: int[]', ')',
      \ '->', 'int[][] { return [[1]] }', 'let int = 7', 'print(int)',
      \ 'async type export interface await'])
setfiletype nexa
call s:Expect('  string:', 'string', 'nexaParameter')
call s:Expect('  string,', 'string', 'nexaType')
call s:Expect('  xs: int[]', '[]', 'nexaTypeArray')
call s:Expect('int[][] { return [[1]] }', 'int', 'nexaType')
call s:Expect('int[][] { return [[1]] }', '[][]', 'nexaTypeArray')
call s:Expect('print(int)', 'int)', 'nexaIdentifier')
for token in ['async', 'type']
  call s:Expect('async type export interface await', token, 'nexaReserved')
endfor
for token in ['export', 'interface', 'await']
  call s:Expect('async type export interface await', token, 'nexaIdentifier')
endfor

" Incomplete strings stop at EOL; incomplete bindings/tags/comments don't throw.
for lines in [
      \ ['let text = "fn state /* unterminated', 'let after = 3'],
      \ ['component Broken { view { <p>{ {x: "}"}.x'],
      \ ['component Broken { view { <input value="fn state'],
      \ ['/* never closed /* nested */ fn fake()'],
      \ ['fn unfinished(x: int', 'let next = 2'],
      \ ['let value = 1e+', 'let next = 2']]
  enew!
  call setline(1, lines)
  setfiletype nexa
  for row in range(1, line('$'))
    for column in range(1, strlen(getline(row)))
      call s:Group(row, column)
    endfor
  endfor
  if lines[0] =~# '^let text'
    call assert_equal('nexaString', s:Group(1, 13))
    call assert_equal('nexaDeclaration', s:Group(2, 1))
  endif
endfor

" Start far down the file, then edit in place and re-query syntax.
enew!
call setline(1, ['component Deep { view { <p>'] + repeat(['fn /* literal */'], 600) + ['{1 + 2}</p> } }'])
setfiletype nexa
call assert_equal('nexaTemplate', s:Group(601, 1))
call assert_equal('nexaNumber', s:Group(602, 2))
call setline(601, '{"fn"}')
call assert_equal('nexaString', s:Group(601, 3))

" Detection on BufNewFile as well as BufRead, without stealing other filetypes.
execute 'edit! ' . fnameescape(tempname() . '.nexa')
call assert_equal('nexa', &filetype)
call assert_equal('nexa', &syntax)
execute 'edit! ' . fnameescape(tempname() . '.js')
call assert_equal('javascript', &filetype)
call assert_notequal('nexa', get(b:, 'current_syntax', ''))

" Switching filetypes restores local options; palette opt-out uses theme links.
enew!
let commentstring = &g:commentstring
let suffixesadd = &g:suffixesadd
setfiletype nexa
setlocal filetype=nexa_test_plain
call assert_equal(commentstring, &commentstring)
call assert_equal(suffixesadd, &suffixesadd)
let g:nexa_spectrum = 0
colorscheme default
call assert_equal(synIDtrans(hlID('Keyword')), synIDtrans(hlID('nexaKeyword')))
call assert_equal(synIDtrans(hlID('Comment')), synIDtrans(hlID('nexaComment')))
call assert_equal('', v:errmsg, 'No Vim runtime errors')

call writefile(v:errors, $NEXA_EDITOR_RESULTS)
if !empty(v:errors)
  cquit
endif
qa!
