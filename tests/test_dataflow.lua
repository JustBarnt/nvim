-- The analysis on its own (lua/utils/dataflow.lua): Lua source in, faded parts out. No editor state, so no child.
local dataflow = require("utils.dataflow")

local eq = MiniTest.expect.equality

--- Focuses on the nth occurrence of `word` on line `line` (1-based) and returns the faded parts as their source text,
--- sorted. nil when there is nothing to focus.
---@param src string
---@param line integer
---@param word string
---@param nth? integer
---@return string[]?
local function faded(src, line, word, nth)
  local lines = vim.split(src, "\n")
  -- Whole words only: the `n` of `function` is not the variable `n`.
  local pattern = "%f[%w_]" .. vim.pesc(word) .. "%f[^%w_]"
  local col, from = nil, 1
  for _ = 1, nth or 1 do
    col = assert(lines[line]:find(pattern, from), "word not on line")
    from = col + 1
  end
  local root = vim.treesitter.get_string_parser(src, "lua"):parse()[1]:root()
  local result = dataflow.analyze_tree(root, src, line - 1, col - 1)
  if not result then
    return nil
  end
  local texts = vim.tbl_map(function(r)
    assert(r[1] == r[3], "multi-line range")
    return lines[r[1] + 1]:sub(r[2] + 1, r[4])
  end, result.faded)
  table.sort(texts)
  return texts
end

local T = MiniTest.new_set()

-- Flowistry's README demo, ported to Lua. The four rows of the spec's acceptance table.
local union = [[
local function union(set, other)
  local orig_len = #set
  for _, el in ipairs(other) do
    table.insert(set, el)
  end
  return orig_len ~= #set
end]]

T["union"] = MiniTest.new_set()

T["union"]["set: keeps what reads it, fades other and the loop header"] = function()
  eq(faded(union, 1, "set"), { "end", "for _, el in ipairs(other) do", "other" })
end

T["union"]["other: keeps the loop, the insert and the return"] = function()
  eq(faded(union, 1, "other"), { "local orig_len = #set", "set" })
end

T["union"]["orig_len: keeps set, where it came from, and the return, where it goes"] = function()
  eq(faded(union, 2, "orig_len"), { "end", "for _, el in ipairs(other) do", "other", "table.insert(set, el)" })
end

-- Only right with reaching definitions: `local orig_len = #set` reads set before the loop changes it.
T["union"]["#set in the return: keeps everything that shaped set, fades orig_len's line"] = function()
  eq(faded(union, 6, "set"), { "local orig_len = #set" })
end

T["nothing to focus"] = function()
  eq(faded(union, 1, "union"), nil) -- the function's own name
  eq(faded("local x = 1", 1, "x"), nil) -- outside a function
  eq(faded(union, 4, "insert"), nil) -- a field name, not a variable
end

T["shadowing"] = function()
  local src = [[
local function f(x)
  local y = x
  local x = 1
  return x + y
end]]
  eq(faded(src, 1, "x"), { "local x = 1" })
  eq(faded(src, 4, "x"), { "local y = x", "x" })
end

T["local x = x reads the outer x"] = function()
  local src = [[
local function f(x)
  local x = x + 1
  return x
end]]
  eq(faded(src, 3, "x"), {})
end

T["control flow: the body of an if depends on its condition"] = function()
  local src = [[
local function g(x, y)
  local r = 0
  if x > 0 then
    r = y
  end
  return r
end]]
  eq(faded(src, 1, "x"), { "local r = 0", "y" })
end

T["an early return guards the rest of the block"] = function()
  local src = [[
local function f(a, b)
  if not a then
    return nil
  end
  local c = b
  return c
end]]
  -- c is only computed when a is set, so the guard's header stays; its return doesn't feed c.
  eq(faded(src, 5, "c"), { "return nil" })
end

T["a method call may change its receiver"] = function()
  local src = [[
local function h(list, item)
  list:add(item)
  return list
end]]
  eq(faded(src, 1, "item"), { "list" })
end

T["a field write changes part of the table"] = function()
  local src = [[
local function k(t, v)
  t.k = v
  return t
end]]
  eq(faded(src, 1, "v"), { "t" })
end

T["a loop runs until nothing changes"] = function()
  local src = [[
local function sum(n)
  local total, i = 0, 1
  while i <= n do
    total = total + i
    i = i + 1
  end
  return total
end]]
  eq(faded(src, 7, "total"), {})
  eq(faded(src, 1, "n"), { "local total, i = 0, 1" })
end

T["a closure writing an outer variable: maybe, and when called"] = function()
  local src = [[
local function f(a)
  local n = 0
  local add = function(v) n = n + v end
  add(a)
  return n
end]]
  -- `local n = 0` stays: the closure only maybe replaces n.
  eq(faded(src, 5, "n"), {})
  -- a reaches n through the call that runs the closure.
  eq(faded(src, 1, "a"), { "local add = function(v) n = n + v end", "local n = 0" })
end

T["goto: every write reaches every read"] = function()
  local src = [[
local function f(a)
  local b = 1
  ::top::
  b = b + a
  if b < 10 then goto top end
  return b
end]]
  eq(faded(src, 1, "a"), { "::top::", "local b = 1" })
end

T["occurrences cover every place the variable appears"] = function()
  local root = vim.treesitter.get_string_parser(union, "lua"):parse()[1]:root()
  local result = assert(dataflow.analyze_tree(root, union, 0, 21))
  eq(#result.occurrences, 4) -- the parameter, #set, table.insert(set, ...), #set
end

-- A closure's own local isn't an outer variable: calls elsewhere don't maybe write it, so a call in the slice doesn't
-- keep an unrelated closure bright.
T["a closure's own locals stay its own"] = function()
  local src = [[
local function f(a, b)
  local add = function(x) local t = x * 2 end
  local r = g(b)
  return r
end]]
  eq(faded(src, 4, "r"), { "a", "local add = function(x) local t = x * 2 end" })
end

return T
