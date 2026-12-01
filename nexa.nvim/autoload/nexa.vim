" The shared palette is also used by the optional Lua override module.
let s:palette = {
      \ 'keywords': '#FF79C6',
      \ 'functions': '#62D6FF',
      \ 'types': '#FFD479',
      \ 'strings': '#A8F58D',
      \ 'numbers': '#FFAD79',
      \ 'components': '#C9A7FF',
      \ 'state': '#F43F5E',
      \ 'operators': '#7CEAD9',
      \ 'comments': '#A1ACBF',
      \ 'text': '#DDE6F3',
      \ 'background': '#151923',
      \ }

" category, theme fallback, approximate 256-color terminal foreground
let s:groups = {
      \ 'nexaKeyword': ['keywords', 'Keyword', 212],
      \ 'nexaDeclaration': ['keywords', 'Keyword', 212],
      \ 'nexaFunctionKeyword': ['keywords', 'Keyword', 212],
      \ 'nexaComponentKeyword': ['keywords', 'Keyword', 212],
      \ 'nexaViewKeyword': ['keywords', 'Keyword', 212],
      \ 'nexaReserved': ['keywords', 'Keyword', 212],
      \ 'nexaBoolean': ['keywords', 'Boolean', 212],
      \ 'nexaNull': ['keywords', 'Constant', 212],
      \ 'nexaFunction': ['functions', 'Function', 81],
      \ 'nexaFunctionCall': ['functions', 'Function', 81],
      \ 'nexaType': ['types', 'Type', 222],
      \ 'nexaTypeArray': ['types', 'Type', 222],
      \ 'nexaString': ['strings', 'String', 156],
      \ 'nexaEscape': ['strings', 'SpecialChar', 156],
      \ 'nexaNumber': ['numbers', 'Number', 216],
      \ 'nexaComponent': ['components', 'Type', 183],
      \ 'nexaComponentName': ['components', 'Type', 183],
      \ 'nexaComponentTag': ['components', 'Type', 183],
      \ 'nexaTagName': ['components', 'Tag', 183],
      \ 'nexaStateKeyword': ['state', 'Keyword', 203],
      \ 'nexaStateName': ['state', 'Identifier', 203],
      \ 'nexaEventAttribute': ['state', 'Special', 203],
      \ 'nexaOperator': ['operators', 'Operator', 116],
      \ 'nexaReturnArrow': ['operators', 'Operator', 116],
      \ 'nexaTagDelimiter': ['operators', 'Delimiter', 116],
      \ 'nexaBindingDelimiter': ['operators', 'Delimiter', 116],
      \ 'nexaAttributeEqual': ['operators', 'Operator', 116],
      \ 'nexaAttribute': ['types', 'Identifier', 222],
      \ 'nexaComment': ['comments', 'Comment', 146],
      \ 'nexaLineComment': ['comments', 'Comment', 146],
      \ 'nexaIdentifier': ['text', 'Normal', 253],
      \ 'nexaVariable': ['text', 'Normal', 253],
      \ 'nexaParameter': ['text', 'Normal', 253],
      \ 'nexaDelimiter': ['text', 'Delimiter', 253],
      \ 'nexaTypeColon': ['text', 'Delimiter', 253],
      \ 'nexaParameters': ['text', 'Normal', 253],
      \ 'nexaTemplate': ['text', 'Normal', 253],
      \ 'nexaTag': ['text', 'Normal', 253],
      \ 'nexaInterpolation': ['text', 'Normal', 253],
      \ 'nexaExpressionBrace': ['text', 'Normal', 253],
      \ }

for s:target in ['nexaVariable', 'nexaStateName', 'nexaFunction',
      \ 'nexaComponentName', 'nexaTemplate', 'nexaTypeColon', 'nexaParameters',
      \ 'nexaReturnArrow', 'nexaType', 'nexaTypeArray']
  let s:groups[s:target . 'GapComment'] = ['comments', 'Comment', 146]
  let s:groups[s:target . 'GapLineComment'] = ['comments', 'Comment', 146]
endfor
unlet s:target

function! nexa#palette() abort
  return copy(s:palette)
endfunction

function! nexa#groups() abort
  return deepcopy(s:groups)
endfunction

function! nexa#highlight() abort
  for [name, spec] in items(s:groups)
    if get(g:, 'nexa_spectrum', 1)
      execute 'highlight default' name 'guifg=' . s:palette[spec[0]]
            \ 'ctermfg=' . spec[2] 'gui=NONE cterm=NONE'
    else
      execute 'highlight default link' name spec[1]
    endif
  endfor
  " Available for an explicit window-local background; never mapped by default.
  if get(g:, 'nexa_spectrum', 1)
    execute 'highlight default nexaNormal guifg=' . s:palette.text
          \ 'guibg=' . s:palette.background 'ctermfg=253 ctermbg=234'
  else
    highlight default link nexaNormal Normal
  endif
endfunction
