if exists('g:loaded_nexa')
  finish
endif
let g:loaded_nexa = 1

" Colorscheme changes may clear syntax colors. Only restore Nexa groups.
augroup nexa_spectrum
  autocmd!
  autocmd ColorScheme * call nexa#highlight()
augroup END
