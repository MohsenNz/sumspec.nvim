-- Color the written sides of a transition, independently of the LSP.
local M = {}
local api = vim.api
local namespace = api.nvim_create_namespace("sumspec_transitions")
local source = "sumspecTransitionSource"
local target = "sumspecTransitionTarget"
local groups = { [source] = "DiffDelete", [target] = "DiffAdd" }
local defaults = {}

local function set_colors()
  for name, diff in pairs(groups) do
    local current = api.nvim_get_hl(0, { name = name, create = false })
    if vim.tbl_isempty(current) or vim.deep_equal(current, defaults[name]) then
      local colors = api.nvim_get_hl(0, { name = diff, link = false, create = false })
      local dark = vim.o.background == "dark"
      local fallback = name == source and (dark and 0x402529 or 0xffe2e2)
        or (dark and 0x203b30 or 0xddf5e3)
      api.nvim_set_hl(0, name, {
        bg = colors.bg or fallback,
        ctermbg = colors.ctermbg or (name == source and (dark and 52 or 224) or (dark and 22 or 194)),
      })
      defaults[name] = api.nvim_get_hl(0, { name = name })
    end
  end
end

local closing = { ["("] = ")", ["["] = "]", ["{"] = "}" }
local is_closer = { [")"] = true, ["]"] = true, ["}"] = true }
local pairs_of_symbols = {
  ["::"] = true, ["=>"] = true, ["->"] = true, ["//"] = true, [">>"] = true,
  ["=="] = true, ["!="] = true, ["<="] = true, [">="] = true,
}
local annotation_end = { ["@"] = true, ["="] = true, ["|"] = true, ["*"] = true }
local boundaries = {
  ["::"] = true, ["=>"] = true, ["->"] = true, ["//"] = true, [">>"] = true, ["@"] = true,
}

-- Read only the tokens needed for range boundaries. Comments and annotation
-- arguments are skipped, but the annotation itself is a boundary token.
local function tokenize(lines)
  local tokens = {}
  local annotation = {}
  for row, line in ipairs(lines) do
    local col = 1
    local opaque = #annotation > 0
    while col <= #line do
      local char = line:sub(col, col)
      local pair = line:sub(col, col + 1)
      if pair == "--" then
        break
      elseif char == '"' then
        local quote = line:find('"', col + 1, true)
        if not quote then
          break
        end
        if not opaque then
          tokens[#tokens + 1] = { text = '"', row = row - 1, first = col - 1, last = quote }
        end
        col = quote + 1
      elseif opaque and #annotation == 0
          and (annotation_end[char] or is_closer[char] or pair == "::") then
        opaque = false
      elseif opaque then
        if closing[char] then
          annotation[#annotation + 1] = closing[char]
        elseif char == annotation[#annotation] then
          annotation[#annotation] = nil
        elseif is_closer[char] then
          annotation = {}
          opaque = false
        end
        col = col + 1
      elseif char:match("%s") then
        col = col + 1
      else
        local annotation_name = char == "@" and line:match("^@[a-z][a-zA-Z0-9]*", col) or nil
        local text = annotation_name and "@" or (pairs_of_symbols[pair] and pair)
          or line:match("^[a-z][a-zA-Z0-9]*%.[a-zA-Z][a-zA-Z0-9]*", col)
          or line:match("^[a-zA-Z_][a-zA-Z0-9_]*", col)
          or line:match("^#[a-z][a-zA-Z0-9]*", col)
          or line:match("^[0-9]+%.[0-9]+", col)
          or line:match("^[0-9]+", col)
          or char
        local last = col - 1 + #(annotation_name or text)
        tokens[#tokens + 1] = { text = text, row = row - 1, first = col - 1, last = last }
        col = last + 1
        opaque = annotation_name ~= nil
      end
    end
  end
  return tokens
end

local function paint(bufnr, lines)
  local tokens = tokenize(lines)
  local function text(index)
    return tokens[index] and tokens[index].text or ""
  end

  -- The contents of a balanced pattern group cannot affect where its
  -- enclosing side ends. Stop at a transition delimiter if a group is open.
  local function after_group(index)
    local stack = { closing[text(index)] }
    index = index + 1
    while #stack > 0 do
      local item = text(index)
      if item == "" or boundaries[item] then
        return nil
      elseif closing[item] then
        stack[#stack + 1] = closing[item]
      elseif is_closer[item] then
        if item ~= stack[#stack] then
          return nil
        end
        stack[#stack] = nil
      end
      index = index + 1
    end
    return index
  end

  local function after_path(index)
    if not (text(index):match("^[A-Z]") or text(index):match("^[a-z][a-zA-Z0-9]*%.[A-Z]")) then
      return nil
    end
    index = index + 1
    while text(index) == "." and text(index + 1):match("^[A-Z]") do
      index = index + 2
    end
    return index
  end

  local function after_shared(index)
    local next_index = after_path(index)
    while next_index do
      if text(next_index) == "[" then
        next_index = after_group(next_index)
      end
      if not next_index or text(next_index) ~= "/" then
        return next_index
      end
      next_index = after_path(next_index + 1)
    end
  end

  local function after_pattern(index)
    local item = text(index)
    local next_index = after_path(index)
    if item == "+" or item == "-" then
      local path_end = after_path(index + 1)
      if path_end and text(path_end) == "[" then
        next_index = path_end
      end
    end
    if next_index then
      if text(next_index) == "." then
        if text(next_index + 1) ~= "{" then
          return nil
        end
        next_index = after_group(next_index + 1)
      else
        if text(next_index) == "[" then
          next_index = after_group(next_index)
        end
        if next_index and text(next_index) == "(" then
          next_index = after_group(next_index)
        end
      end
    elseif item == "-" and text(index + 1):match("^[0-9]") then
      local minus, number = tokens[index], tokens[index + 1]
      if minus.row == number.row and minus.last == number.first then
        next_index = index + 2
      end
    elseif item == "[" or item == "(" then
      next_index = after_group(index)
    elseif item == '"' or item:match("^[0-9]") or item:match("^[a-z][a-zA-Z0-9]*$") then
      next_index = index + 1
    end
    if not next_index then
      return nil
    end
    while text(next_index) == "'" do
      next_index = next_index + 1
    end
    if text(next_index):match("^#[a-z]") then
      next_index = next_index + 1
    end
    return next_index
  end

  local function after_side(index, shared)
    local next_index = after_pattern(index)
    while shared and next_index do
      local item = text(next_index)
      if item ~= "*" and item ~= "+" and item ~= "-" then
        break
      end
      next_index = after_pattern(next_index + 1)
    end
    return next_index
  end

  local mode = vim.g.sumspec_transition_backgrounds
  local full = mode == "full" or mode == true or mode == 1

  local function mark(row, col, end_col, group)
    api.nvim_buf_set_extmark(bufnr, namespace, row, col, {
      end_col = end_col,
      hl_group = group,
      priority = vim.hl.priorities.semantic_tokens + 4,
    })
  end

  local function highlight(first, after, group)
    if not full then
      local start = tokens[first]
      local row, col = start.row, start.first
      -- Extmark columns are zero-based, Lua string indices are one-based.
      if mode ~= "first" and col > 0 and lines[row + 1]:sub(col, col):match("%s") then
        col = col - 1
      end
      mark(row, col, col + 1, group)
      return
    end

    -- One range per occupied line, excluding indentation and comments.
    while first < after do
      local start = tokens[first]
      local last = first + 1
      while last < after and tokens[last].row == start.row do
        last = last + 1
      end
      mark(start.row, start.first, tokens[last - 1].last, group)
      first = last
    end
  end

  local function after_target(index, shared)
    local next_index = after_side(index, shared)
    if not next_index then
      return index
    end
    highlight(index, next_index, target)
    if text(next_index) == ">>" and text(next_index + 1):match("^[a-z][a-zA-Z0-9]*%.[a-z]") then
      next_index = next_index + 2
      if text(next_index) == "(" then
        next_index = after_group(next_index) or next_index
      end
    end
    while text(next_index) == "@" do
      next_index = next_index + 1
    end
    return next_index
  end

  local function after_branch(index, shared)
    local next_index = after_side(index, shared)
    if not next_index then
      return index
    end
    local delimiter = text(next_index)
    if shared and delimiter == "=>" then
      highlight(index, next_index, source)
      return next_index
    end
    if delimiter ~= "->" and delimiter ~= "//" then
      return next_index
    end
    highlight(index, next_index, source)
    if delimiter == "->" then
      return after_target(next_index + 1, shared)
    end
    while text(next_index) == "//" do
      next_index = next_index + 1
      while text(next_index) ~= "" and not boundaries[text(next_index)] do
        next_index = next_index + 1
      end
      if text(next_index) ~= "->" then
        break
      end
      next_index = after_target(next_index + 1, shared)
    end
    return next_index
  end

  local index = 1
  while index <= #tokens do
    if text(index) == "::" and text(index - 1) ~= "__init" then
      local shared = after_shared(index + 1)
      if shared and text(shared) == "=>" then
        index = shared
        repeat
          index = after_branch(index + 1, true)
        until text(index) ~= "=>"
      else
        index = after_branch(index + 1, false)
      end
    else
      index = index + 1
    end
  end
end

local function refresh(bufnr)
  api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
  paint(bufnr, api.nvim_buf_get_lines(bufnr, 0, -1, false))
end

local function buffer_group(bufnr)
  return "sumspec_transitions_" .. bufnr
end

function M.attach(bufnr)
  if vim.g.sumspec_transition_backgrounds == false or vim.g.sumspec_transition_backgrounds == 0 then
    return
  end
  set_colors()
  local colors = api.nvim_create_augroup("sumspec_transition_colors", { clear = true })
  api.nvim_create_autocmd("ColorScheme", { group = colors, callback = set_colors })
  local group = api.nvim_create_augroup(buffer_group(bufnr), { clear = true })
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP", "BufWinEnter" }, {
    group = group,
    buffer = bufnr,
    callback = function() refresh(bufnr) end,
  })
  api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = bufnr,
    callback = function() M.detach(bufnr) end,
  })
  refresh(bufnr)
end

function M.detach(bufnr)
  pcall(api.nvim_del_augroup_by_name, buffer_group(bufnr))
  api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
end

return M
