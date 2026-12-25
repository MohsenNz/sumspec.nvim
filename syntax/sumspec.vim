" Vim syntax file for SumSpec. The language is defined in the sumspec
" repository: spec/sumspec.md and spec/grammar.ebnf.
"
" A fallback: the language server's semantic tokens colour the names by
" what they are and override this once it attaches. This file colours a
" spec before then, and the parts the server leaves alone (operators,
" brackets, a definition that doesn't parse).
"
" Keep it in sync with the grammar when the language changes.

if exists('b:current_syntax')
  finish
endif

syntax case match

" A guard can span lines: parse from the start so a line inside one knows
" it is. Specs are small, so this is cheap.
syntax sync fromstart

" Spell-check comments only, not names like FileState or checkoutCommit.
syntax spell notoplevel

" Names: a type or variant starts upper case; after a dot it's usually a
" variant. An event is defined at the start of a line.
syntax match sumspecType '\<\u\w*'
syntax match sumspecVariant '\.\s*\zs\u\w*'
syntax match sumspecEvent '^\l\w*'
syntax match sumspecNaming '#\l\w*'
" A qualified name, core.Todos or core.toggleTodo: a name of the base
" spec in __imports or a module in __uses. Defined after the names
" above, so it wins where it starts.
syntax match sumspecQualified '\<\l\w*\.\a\w*' contains=sumspecQualifier,sumspecQualifiedType,sumspecQualifiedEvent
syntax match sumspecQualifier contained '\<\l\w*\ze\.'
syntax match sumspecQualifiedType contained '\.\zs\u\w*'
syntax match sumspecQualifiedEvent contained '\.\zs\l\w*'
" An annotation's arguments are opaque text (grammar: ARGUMENTS): dimmed,
" up to the end of the line, a comment, or, outside brackets, one of
" @ = | * :: or an unmatched closing bracket. Brackets nest and may span
" lines; a string is one unit.
syntax match sumspecAnnotation '@\l\w*' nextgroup=sumspecAnnotationArgs skipwhite
syntax region sumspecAnnotationArgs contained
      \ start='\%([@=|*)\]}]\|::\|--\)\@!\S'
      \ end='$' end='\ze--' end='\ze\%([@=|*)\]}]\|::\)'
      \ contains=sumspecArgBrackets,sumspecArgString
syntax region sumspecArgBrackets contained matchgroup=sumspecAnnotationArgs start='(' end=')' contains=sumspecArgBrackets,sumspecArgString,sumspecComment
syntax region sumspecArgBrackets contained matchgroup=sumspecAnnotationArgs start='\[' end=']' contains=sumspecArgBrackets,sumspecArgString,sumspecComment
syntax region sumspecArgBrackets contained matchgroup=sumspecAnnotationArgs start='{' end='}' contains=sumspecArgBrackets,sumspecArgString,sumspecComment
syntax region sumspecArgString contained start=+"+ end=+"+ oneline

" __module, __uses, __imports, __atomics, __events, __annotations, __init, ...
syntax match sumspecKeyword '\<__\a\w*'
" Words only in a guard, a list type or an element path (L[each #x in xs]).
syntax keyword sumspecKeyword by not and or in each

syntax match sumspecNumber '\<\d\+\%(\.\d\+\)\=\>'
syntax region sumspecString start=+"+ end=+"+ oneline

" Commas separate inputs, bindings and named pattern arguments.
" The + and - operators also prefix keyed updates: +L[k](...) and -L[k].
syntax match sumspecOperator '\.\\\|::\|->\|=>\|//\|>>\|==\|!=\|<=\|>=\|[-|*+=<>/,'']'

" A dot before a lowercase name or _ starts the bindings. Stop at the first
" transition so names on either side of the arrow keep their own colours.
syntax region sumspecInputBindings matchgroup=sumspecOperator
      \ start='\.\ze\%(\_s\|--.*$\)*[a-z_]' end='::' end='^\s*$'
      \ contains=sumspecInputName,sumspecOperator,sumspecComment
syntax match sumspecInputName contained '\<\l\w*'
syntax match sumspecOperator contained '\<_\>'

" A guard, from // up to its ->: dimmed, so the source and target stand
" out. Its words and a comment keep their colours. A blank line ends a
" guard with no -> (a parse error).
syntax match sumspecPredicate '\<\%(\l\w*\.\)\=\l\w*\ze\s*('
syntax region sumspecGuard matchgroup=sumspecOperator start='//' end='\ze->' end='^\s*$' keepend contains=sumspecPredicate,sumspecKeyword,sumspecOtherwise,sumspecListLength,sumspecComment
syntax match sumspecListLength contained '\%([a-z][a-zA-Z0-9_]*\.\)\@<=len\>'
syntax match sumspecOtherwise contained '\%(//\_s*\)\@<=\<otherwise\>\ze\_s*->'

" Last, so that -- wins over the - operator.
syntax keyword sumspecTodo TODO FIXME XXX contained
syntax match sumspecComment '--.*$' contains=@Spell,sumspecTodo

highlight default link sumspecType Type
highlight default link sumspecVariant Constant
highlight default link sumspecEvent Function
highlight default link sumspecNaming Identifier
highlight default link sumspecInputName sumspecNaming
highlight default link sumspecQualifier Include
highlight default link sumspecQualifiedType sumspecType
highlight default link sumspecQualifiedEvent sumspecEvent
highlight default link sumspecAnnotation PreProc
highlight default link sumspecKeyword Keyword
highlight default link sumspecListLength Keyword
highlight default link sumspecNumber Number
highlight default link sumspecString String
highlight default link sumspecOperator Operator
highlight default link sumspecGuard Comment
highlight default link sumspecPredicate Function
highlight default link sumspecOtherwise Keyword
highlight default link sumspecAnnotationArgs Comment
highlight default link sumspecArgBrackets sumspecAnnotationArgs
highlight default link sumspecArgString sumspecAnnotationArgs
highlight default link sumspecComment Comment
highlight default link sumspecTodo Todo

let b:current_syntax = 'sumspec'
