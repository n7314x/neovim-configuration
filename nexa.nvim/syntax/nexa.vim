" Nexa 0.5: keep aligned with src/lexer.cpp, src/parser.cpp and the spec.
if exists('b:current_syntax')
  finish
endif

syntax case match
syntax iskeyword 48-57,A-Z,a-z,_

" Preserve declaration context across whitespace AND comments. These contained
" comment variants resume the same nextgroup, including after nested blocks.
let s:contexts = {}
function! s:Next(command, target) abort
  let comments = a:target . 'GapComment,' . a:target . 'GapLineComment'
  let tail = ' nextgroup=' . a:target . ',' . comments . ' skipwhite skipnl skipempty'
  execute a:command . tail
  if !has_key(s:contexts, a:target)
    execute 'syntax region' a:target . 'GapComment matchgroup=nexaComment start=+/\*+ end=+\*/+ contained contains=nexaComment' . tail
    execute 'syntax match' a:target . 'GapLineComment +//[^\r\n]*+ contained' . tail
    let s:contexts[a:target] = 1
  endif
endfunction

" Ordinary identifiers stay neutral. Uppercase references are component hints;
" declaration and annotation contexts below take precedence over this heuristic.
syntax match nexaIdentifier "\<[A-Za-z_][A-Za-z0-9_]*\>"
syntax match nexaComponent "\<[A-Z][A-Za-z0-9_]*\>"
syntax match nexaFunctionCall "\<[A-Za-z_][A-Za-z0-9_]*\>\ze[ \t]*("
syntax match nexaNumber "\<[0-9]\+\%(\.[0-9]\+\)\?\%([eE][+-]\?[0-9]\+\)\?\>"
syntax match nexaOperator "->\|&&\|||\|[+*/=!<>-]=\?\|%"
syntax match nexaDelimiter "[(){}\[\],:;.]"

syntax keyword nexaKeyword use from when otherwise each in while return
" Reserved by the lexer, not implemented statements.
syntax keyword nexaReserved type async
syntax keyword nexaBoolean true false
syntax keyword nexaNull null
call s:Next('syntax keyword nexaDeclaration let var', 'nexaVariable')
call s:Next('syntax keyword nexaStateKeyword state', 'nexaStateName')
call s:Next('syntax keyword nexaFunctionKeyword fn', 'nexaFunction')
call s:Next('syntax keyword nexaComponentKeyword component', 'nexaComponentName')
call s:Next('syntax keyword nexaViewKeyword view', 'nexaTemplate')

call s:Next('syntax match nexaVariable "\<[A-Za-z_][A-Za-z0-9_]*\>" contained', 'nexaTypeColon')
call s:Next('syntax match nexaStateName "\<[A-Za-z_][A-Za-z0-9_]*\>" contained', 'nexaTypeColon')
syntax match nexaComponentName "\<[A-Za-z_][A-Za-z0-9_]*\>" contained
call s:Next('syntax match nexaFunction "\<[A-Za-z_][A-Za-z0-9_]*\>" contained', 'nexaParameters')
call s:Next('syntax region nexaParameters matchgroup=nexaDelimiter start="(" end=")" contained contains=nexaParameter,nexaTypeColon,nexaDelimiter,nexaComment,nexaLineComment', 'nexaReturnArrow')
call s:Next('syntax match nexaParameter "\<[A-Za-z_][A-Za-z0-9_]*\>" contained', 'nexaTypeColon')
call s:Next('syntax match nexaTypeColon ":" contained', 'nexaType')
call s:Next('syntax match nexaReturnArrow "->" contained', 'nexaType')
call s:Next('syntax keyword nexaType int float number bool boolean string void contained', 'nexaTypeArray')
call s:Next('syntax match nexaTypeArray "\[\_s*\]" contained', 'nexaTypeArray')

" Strings stop at a newline even while incomplete. Escaped quotes and braces
" cannot open comments, terminate bindings, or enter template mode.
syntax region nexaString start=+"+ skip=+\\.+ end=+"+ end=+$+ oneline contains=nexaEscape
syntax match nexaEscape +\\[nrt"\\]+ contained
syntax match nexaLineComment +//[^\r\n]*+
syntax region nexaComment start=+/\*+ end=+\*/+ contains=nexaComment

syntax cluster nexaExpression contains=nexaIdentifier,nexaComponent,nexaFunctionCall,nexaNumber,nexaOperator,nexaDelimiter,nexaBoolean,nexaNull,nexaString,nexaLineComment,nexaComment,nexaExpressionBrace
" Recursion balances nested object literals separately from the outer binding.
syntax region nexaExpressionBrace matchgroup=nexaDelimiter start="{" end="}" contained contains=@nexaExpression
syntax region nexaInterpolation matchgroup=nexaBindingDelimiter start="{" end="}" contained contains=@nexaExpression

" Code rules are deliberately absent from literal view text and tag attributes.
" No keepend: strings, comments, tags and bindings shield their own delimiters.
syntax region nexaTemplate matchgroup=nexaDelimiter start="{" end="}" contained contains=nexaTag,nexaInterpolation
syntax region nexaTag matchgroup=nexaTagDelimiter start=+<\_s*/\?\ze\_s*[A-Za-z_]+ end=+/\?>+ contained contains=nexaAttribute,nexaEventAttribute,nexaAttributeEqual,nexaTagName,nexaComponentTag,nexaString,nexaInterpolation,nexaComment,nexaLineComment
syntax match nexaAttribute "\<[A-Za-z_][A-Za-z0-9_-]*\>" contained
syntax match nexaEventAttribute "\<on:[A-Za-z_][A-Za-z0-9_-]*\>" contained
syntax match nexaAttributeEqual "=" contained
syntax match nexaTagName "\%(<\_s*/\?\_s*\)\@<=[A-Za-z_][A-Za-z0-9_-]*" contained
syntax match nexaComponentTag "\%(<\_s*/\?\_s*\)\@<=[A-Z][A-Za-z0-9_-]*" contained

" Correct context even when opening or jumping deep into a component/comment.
syntax sync fromstart

call nexa#highlight()
let b:current_syntax = 'nexa'
delfunction s:Next
unlet s:contexts
