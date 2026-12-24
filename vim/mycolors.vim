" Wallust generated colorscheme — do not edit manually
let g:colors_name = "mycolors"

if exists('syntax_on')
  syntax reset
endif

set background=dark
hi clear

if has('termguicolors')
  set termguicolors
endif

" Terminal escape codes for italic/bold (required for foot, alacritty, etc.)
let &t_ZH="\e[3m"
let &t_ZR="\e[23m"
let &t_md="\e[1m"
let &t_me="\e[0m"

highlight Normal       guifg=#F5F1E7 guibg=#191918 cterm=NONE
highlight LineNr       guifg=#737373 guibg=NONE cterm=NONE
highlight CursorLineNr guifg=#9DC573 gui=bold cterm=bold
highlight CursorLine   guibg=#1E1E1E cterm=NONE
highlight Comment      guifg=#8B8B8A gui=italic cterm=italic
highlight Constant     guifg=#66A9C4 gui=bold cterm=bold
highlight String       guifg=#61B78D gui=italic cterm=italic
highlight Identifier   guifg=#949DD8 cterm=NONE
highlight Function     guifg=#94C066 gui=bold cterm=bold
highlight Statement    guifg=#C8A666 gui=bold cterm=bold
highlight Type         guifg=#66A9C4 gui=bold,italic cterm=bold,italic
highlight PreProc      guifg=#D08CB2 gui=italic cterm=italic
highlight Special      guifg=#D08CB2 gui=bold cterm=bold
highlight Visual       guibg=#40403F cterm=NONE
highlight Search       guifg=#191918 guibg=#94C066 gui=bold cterm=bold
highlight StatusLine   guifg=#F5F1E7 guibg=#222221 gui=bold cterm=bold
highlight StatusLineNC guifg=#737373 guibg=#1E1E1E cterm=NONE
highlight VertSplit    guifg=#313130 guibg=NONE cterm=NONE
highlight SignColumn   guibg=NONE
highlight Pmenu        guifg=#F5F1E7 guibg=#1D1D1C cterm=NONE
highlight PmenuSel     guifg=#191918 guibg=#66A9C4 gui=bold cterm=bold
highlight Underlined   guifg=#949DD8 gui=underline,italic cterm=underline,italic
highlight SpellBad     gui=undercurl guisp=#C8A666 cterm=underline
highlight SpellCap     gui=NONE cterm=NONE
highlight SpellRare    gui=NONE cterm=NONE
highlight SpellLocal   gui=NONE cterm=NONE

" Extra groups for richer highlighting
highlight Keyword      guifg=#C8A666 gui=bold cterm=bold
highlight Number       guifg=#66A9C4 gui=bold cterm=bold
highlight Float        guifg=#66A9C4 gui=bold cterm=bold
highlight Boolean      guifg=#66A9C4 gui=bold,italic cterm=bold,italic
highlight Operator     guifg=#F5F1E7 cterm=NONE
highlight Delimiter    guifg=#8B8B8A cterm=NONE
highlight Title        guifg=#949DD8 gui=bold cterm=bold
highlight Todo         guifg=#9DC573 guibg=NONE gui=bold,italic cterm=bold,italic
highlight MatchParen   guifg=#F5F1E7 guibg=#3344B5 gui=bold cterm=bold
highlight ErrorMsg     guifg=#CDAD73 guibg=NONE gui=bold cterm=bold
highlight WarningMsg   guifg=#94C066 gui=bold cterm=bold
highlight DiffAdd      guifg=#61B78D guibg=NONE gui=bold cterm=bold
highlight DiffChange   guifg=#94C066 guibg=NONE cterm=NONE
highlight DiffDelete   guifg=#C8A666 guibg=NONE gui=bold cterm=bold
highlight Folded       guifg=#828281 guibg=#1E1E1E gui=italic cterm=italic
