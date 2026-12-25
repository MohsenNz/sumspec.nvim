-- Run from the plugin root with nvim --headless -u NONE -i NONE -l test/transition.lua.
local api = vim.api
local source = "sumspecTransitionSource"
local target = "sumspecTransitionTarget"

local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
end

vim.opt.runtimepath:prepend(vim.uv.cwd())
vim.o.termguicolors = true
vim.cmd("filetype plugin on")
vim.cmd("syntax on")

local function edit(lines)
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.cmd("setfiletype sumspec")
end

local function marks()
  local namespace = api.nvim_get_namespaces().sumspec_transitions
  local result = {}
  for _, mark in ipairs(api.nvim_buf_get_extmarks(0, namespace, 0, -1, { details = true })) do
    local _, row, col, options = unpack(mark)
    local span = api.nvim_buf_get_text(0, row, col, options.end_row, options.end_col, {})[1]
    result[#result + 1] = { row + 1, span, options.hl_group }
  end
  return result
end

edit({
  "press :: App(",
  "  State.Off",
  ") // ready -> State.On",
  "  // otherwise -> App(",
  "    State.Waiting)",
  "change :: App => Count * Name -> -Items[i] => Items[j] -> Count",
})
local initials = {
  { 1, "A", source }, { 3, "S", target }, { 4, "A", target },
  { 6, "C", source }, { 6, "-", target }, { 6, "I", source }, { 6, "C", target },
}
equal(marks(), {
  { 1, " ", source }, { 3, " ", target }, { 4, " ", target },
  { 6, " ", source }, { 6, " ", target }, { 6, " ", source }, { 6, " ", target },
})
vim.g.sumspec_transition_backgrounds = "first"
api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
equal(marks(), initials)

vim.g.sumspec_transition_backgrounds = "space"
api.nvim_buf_set_lines(0, 0, -1, false, {
  "e", [[  .\ X . x]], "  :: A", "  => B", "  => C", "  // x >= 10", "  -> D",
})
api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
equal(marks(), { { 4, " ", source }, { 5, " ", source }, { 7, " ", target } })

api.nvim_buf_set_lines(0, 0, -1, false, {
  "press ::App->State",
  "next ::",
  "Start ->",
  "   End",
  "tab ::\tSource ->\tTarget",
})
api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
equal(marks(), {
  { 1, "A", source }, { 1, "S", target },
  { 3, "S", source }, { 4, " ", target },
  { 5, "\t", source }, { 5, "\t", target },
})
local ns = api.nvim_get_namespaces().sumspec_transitions
equal(api.nvim_buf_get_extmarks(0, ns, { 3, 0 }, { 3, -1 }, {})[1][3], 2)

vim.cmd("bwipeout!")
vim.g.sumspec_transition_backgrounds = "full"
edit({
  "__init :: App(State.Off)",
  "press .\\ Action . x :: App(State.Off) -> App(State.On) -- :: Fake -> Fake",
  "  :: App / Items[each #key] => State.On * Count#n // n > 0 -> State.Off * Count(n - 1)",
  '    @effect (":: Fake -> Fake" *',
  '             "=> Fake -> Fake")',
  '    // x == "->" -> State.Waiting >> core.change(key)',
  "    // otherwise -> State.Done => State.Done -> State.Off",
  "multi :: App(",
  "    -- no background here ->",
  "    State.{Off | Waiting}",
  "  ) -> App(",
  '    Label("café -> // :: =>") * State.On',
  "  )",
  'layer.foo :: App => Items[i] -> -Items[i] * +Items[j](Name("x")) * Count(n + 1)',
  "broken :: App( -> State.Off",
  "next :: App ->",
  "  :: App(State.Off) -> App(State.On)",
  'literal :: Label("a") -> "é"',
  "negative :: Score -> -2.5",
  "finalizeSale",
  [[  .\ SaleId, PaidAmount(#paid)]],
  "   . sale, -- receipt",
  "     _",
  "  :: Commerce -> Commerce",
  [[choose .\ core.State.Ready.choice :: X -> Y]],
  [[skip .\ Flag . _ :: X -> Y]],
  "move :: App => A * X => B * Y => C * Z -> D",
})
equal(marks(), {
  { 2, "App(State.Off)", source }, { 2, "App(State.On)", target },
  { 3, "State.On * Count#n", source }, { 3, "State.Off * Count(n - 1)", target },
  { 6, "State.Waiting", target },
  { 7, "State.Done", target }, { 7, "State.Done", source }, { 7, "State.Off", target },
  { 8, "App(", source }, { 10, "State.{Off | Waiting}", source },
  { 11, ")", source }, { 11, "App(", target },
  { 12, 'Label("café -> // :: =>") * State.On', target }, { 13, ")", target },
  { 14, "Items[i]", source }, { 14, '-Items[i] * +Items[j](Name("x")) * Count(n + 1)', target },
  { 16, "App", source },
  { 17, "App(State.Off)", source }, { 17, "App(State.On)", target },
  { 18, 'Label("a")', source }, { 18, '"é"', target },
  { 19, "Score", source }, { 19, "-2.5", target },
  { 24, "Commerce", source }, { 24, "Commerce", target },
  { 25, "X", source }, { 25, "Y", target },
  { 26, "X", source }, { 26, "Y", target },
  { 27, "A * X", source }, { 27, "B * Y", source }, { 27, "C * Z", source }, { 27, "D", target },
})

local function syntax(row, text, group)
  local line = api.nvim_buf_get_lines(0, row - 1, row, false)[1]
  local first, last = line:find(text, 1, true)
  assert(first, text)
  for col = first, last do
    equal(vim.fn.synIDattr(vim.fn.synID(row, col, 1), "name"), group)
  end
end

syntax(2, [[.\]], "sumspecOperator")
syntax(22, ".", "sumspecOperator")
syntax(2, "x", "sumspecInputName")
syntax(2, "::", "sumspecOperator")
syntax(2, "App", "sumspecType")
syntax(21, [[.\]], "sumspecOperator")
syntax(21, "#paid", "sumspecNaming")
syntax(22, "sale", "sumspecInputName")
syntax(22, ",", "sumspecOperator")
syntax(22, "-- receipt", "sumspecComment")
syntax(23, "_", "sumspecOperator")
syntax(24, "::", "sumspecOperator")
syntax(24, "Commerce", "sumspecType")
syntax(25, "Ready", "sumspecVariant")
syntax(25, "choice", "sumspecInputName")
syntax(26, "_", "sumspecOperator")

api.nvim_buf_set_lines(0, 0, -1, false, { "press :: A -> B", "XY" })
api.nvim_exec_autocmds("TextChangedI", { buffer = 0 })
equal(marks(), { { 1, "A", source }, { 1, "B", target } })

-- Check the actual rendered cell against reference cells with explicit colors.
api.nvim_set_hl(0, "DiffDelete", { bg = 0x654321, fg = 0xff0000, bold = true })
api.nvim_set_hl(0, "DiffAdd", { bg = 0x214365, fg = 0x00ff00 })
api.nvim_exec_autocmds("ColorScheme", {})
local bg = api.nvim_get_hl(0, { name = source })
equal(bg.bg, 0x654321)
equal(bg.fg, nil)
equal(bg.bold, nil)
equal(api.nvim_get_hl(0, { name = target }).bg, 0x214365)
api.nvim_set_hl(0, "TestSyntax", { fg = 0x123456, italic = true })
api.nvim_set_hl(0, "TestSyntaxAndBg", { fg = 0x123456, italic = true, bg = bg.bg, ctermbg = bg.ctermbg })
api.nvim_set_hl(0, "TestSemantic", { fg = 0x345612, bold = true })
api.nvim_set_hl(0, "TestSemanticAndBg", { fg = 0x345612, italic = true, bold = true, bg = bg.bg, ctermbg = bg.ctermbg })
vim.cmd("syntax match TestSyntax /A/")
vim.cmd("syntax match TestSyntaxAndBg /X/")
vim.cmd("syntax match TestSemanticAndBg /Y/")
vim.cmd.redraw()
equal(vim.fn.screenattr(1, 10), vim.fn.screenattr(2, 1))
local semantic = api.nvim_create_namespace("test_semantic")
api.nvim_buf_set_extmark(0, semantic, 0, 9, {
  end_col = 10,
  hl_group = "TestSemantic",
  priority = vim.hl.priorities.semantic_tokens,
})
vim.cmd.redraw()
equal(vim.fn.screenattr(1, 10), vim.fn.screenattr(2, 2))

api.nvim_set_hl(0, source, { bg = 0x553333 })
api.nvim_set_hl(0, "DiffDelete", { bg = 0x884444 })
api.nvim_exec_autocmds("ColorScheme", {})
equal(api.nvim_get_hl(0, { name = source }).bg, 0x553333)

vim.bo.filetype = "text"
equal(marks(), {})
api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
equal(marks(), {})

vim.bo.filetype = "sumspec"
local wiped = api.nvim_get_current_buf()
vim.cmd("bwipeout!")
equal(vim.fn.exists("#sumspec_transitions_" .. wiped), 0)

vim.g.sumspec_transition_backgrounds = false
edit({ "press :: A -> B" })
equal(marks(), {})
api.nvim_exec_autocmds("TextChangedP", { buffer = 0 })
equal(marks(), {})
