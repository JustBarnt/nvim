-- The analysis on JavaScript and TypeScript (lua/utils/dataflow/js.lua): source in, faded parts out. The svelte case
-- uses a buffer, for the injected script at the cursor.
local dataflow = require("utils.dataflow")

local eq = MiniTest.expect.equality

--- The column (1-based) of the nth whole-word occurrence of `word` in `text`.
---@param text string
---@param word string
---@param nth? integer
---@return integer
local function find(text, word, nth)
  local pattern = "%f[%w_]" .. vim.pesc(word) .. "%f[^%w_]"
  local col, from = nil, 1
  for _ = 1, nth or 1 do
    col = assert(text:find(pattern, from), "word not on line")
    from = col + 1
  end
  return col
end

---@param result utils.dataflow.Result?
---@param lines string[]
---@return string[]?
local function texts(result, lines)
  if not result then
    return nil
  end
  local out = vim.tbl_map(function(r)
    assert(r[1] == r[3], "multi-line range")
    return lines[r[1] + 1]:sub(r[2] + 1, r[4])
  end, result.faded)
  table.sort(out)
  return out
end

--- Focuses on the nth occurrence of `word` on line `line` (1-based) and returns the faded parts as their source text,
--- sorted. nil when there is nothing to focus.
---@param src string
---@param line integer
---@param word string
---@param nth? integer
---@param lang? string "typescript" when nil
---@return string[]?
local function faded(src, line, word, nth, lang)
  lang = lang or "typescript"
  local lines = vim.split(src, "\n")
  local col = find(lines[line], word, nth)
  local root = vim.treesitter.get_string_parser(src, lang):parse()[1]:root()
  return texts(dataflow.analyze_tree(root, src, line - 1, col - 1, lang), lines)
end

-- Neovim bundles no JavaScript or TypeScript parser: these use the ones the terminal config installed (see
-- test_dataflow_cs.lua). Without them, skip rather than fail.
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      for _, lang in ipairs { "javascript", "typescript", "tsx" } do
        if not vim.treesitter.language.add(lang) then
          MiniTest.skip("no " .. lang .. " parser installed; start the terminal Neovim once")
        end
      end
    end,
  },
}

-- Flowistry's README demo, ported to TypeScript: the same four rows as for the other languages.
local union = [[
function union(set: Set<number>, other: number[]): boolean {
  const origLen = set.size;
  for (const el of other) {
    set.add(el);
  }
  return origLen !== set.size;
}]]

T["union"] = MiniTest.new_set()

T["union"]["set: keeps what reads it, fades other and the loop header"] = function()
  eq(faded(union, 1, "set"), { "for (const el of other)", "other: number[]", "{", "}" })
end

T["union"]["other: keeps the loop, the add and the return"] = function()
  eq(faded(union, 1, "other"), { "const origLen = set.size;", "set: Set<number>" })
end

T["union"]["origLen: keeps set, where it came from, and the return"] = function()
  eq(faded(union, 2, "origLen"), { "for (const el of other)", "other: number[]", "set.add(el);", "{", "}" })
end

T["union"]["set.size in the return: keeps everything that shaped set, fades origLen's line"] = function()
  eq(faded(union, 6, "set"), { "const origLen = set.size;" })
end

T["nothing to focus"] = function()
  eq(faded(union, 1, "union"), nil) -- the function's name
  eq(faded(union, 1, "number"), nil) -- a type
  eq(faded(union, 4, "add"), nil) -- a method name
end

T["var is hoisted: one variable for the whole function, `var x;` changes nothing"] = function()
  local src = [[
function f(a) {
  x = a;
  var y = 1;
  var x;
  return x;
}]]
  eq(faded(src, 5, "x", 1, "javascript"), { "var x;", "var y = 1;" })
end

T["let is block-scoped: the inner r is another variable"] = function()
  local src = [[
function f(a, b) {
  let r = a;
  {
    let r = b;
    r += 1;
  }
  return r;
}]]
  eq(faded(src, 7, "r", 1, "javascript"), { "b", "let r = b;", "r += 1;" })
end

T["destructuring declares each name"] = function()
  local src = [[
function f(o, p) {
  const { a, b: c } = o;
  const [d] = p;
  return a + d;
}]]
  eq(faded(src, 4, "a", 1, "javascript"), { "const [d] = p;", "p" })
end

T["a closure's writes count where it is called"] = function()
  local src = [[
function f(a, b) {
  let n = 0;
  const add = (x) => { const t = x; n += t; };
  add(a);
  return n;
}]]
  eq(faded(src, 5, "n", 1, "javascript"), { "b" })
end

T["calls"] = MiniTest.new_set()

T["calls"]["a primitive argument can't change: by type annotation"] = function()
  local src = [[
function f(n: number, o: object) {
  use(n);
  use(o);
  return n;
}]]
  eq(faded(src, 4, "n"), { "o: object", "use(n);", "use(o);" })
end

T["calls"]["an object argument may change"] = function()
  local src = [[
function f(n: number, o: object) {
  use(n);
  use(o);
  return o;
}]]
  eq(faded(src, 4, "o"), { "n: number", "use(n);" })
end

T["calls"]["a primitive argument can't change: by initial value"] = function()
  local src = [[
function f(o) {
  let i = 0;
  bump(i);
  return i;
}]]
  eq(faded(src, 4, "i", 1, "javascript"), { "bump(i);", "o" })
end

T["calls"]["a query doesn't change its object, a mutator does"] = function()
  local src = [[
function f(xs, ys) {
  const n = xs.includes(1);
  ys.push(n);
  return xs;
}]]
  eq(faded(src, 4, "xs", 1, "javascript"), { "const n = xs.includes(1);", "ys", "ys.push(n);" })
end

T["calls"]["console and Math only read"] = function()
  local src = [[
let a = 1;
let b = 2;
console.log(a, Math.max(a, b));
a = 3;]]
  eq(faded(src, 1, "a", 1, "javascript"), { "a = 3;", "let b = 2;" })
end

T["this.prop is a variable"] = function()
  local src = [[
class C {
  m(a, x) {
    this.count = a;
    this.other = 1;
    this.items.push(x);
    return this.count + this.items.length;
  }
}]]
  eq(faded(src, 6, "count", 1, "javascript"), { "this.items.push(x);", "this.other = 1;", "x" })
  eq(faded(src, 6, "items", 1, "javascript"), { "a", "this.count = a;", "this.other = 1;" })
end

T["switch: a case depends on the switch and its own label"] = function()
  local src = [[
function f(k, a) {
  let r = 0;
  switch (k) {
    case 1:
      r = a;
      break;
    case 2:
      r = 2;
      break;
  }
  return r;
}]]
  eq(faded(src, 5, "r", 1, "javascript"), { "break;", "break;", "case 2:", "let r = 0;", "r = 2;" })
end

T["try: the catch fades with its body"] = function()
  local src = [[
function f(a) {
  let r = 0;
  try {
    r = parse(a);
  } catch (e) {
    log(e);
  }
  return r;
}]]
  eq(faded(src, 8, "r", 1, "javascript"), { "catch (e)", "log(e);", "{", "}" })
end

-- From a real file: the cursor on `var jsonData;` used to fade everything, since a declaration without a value neither
-- reads nor writes.
T["a declaration without a value stands for the whole variable"] = function()
  local src = [[
function f(responseData) {
  var jsonData;
  try {
    jsonData = JSON.parse(responseData);
  } catch (e) {
    log(e);
  }
  if (!jsonData) return "";
  return jsonData.id;
}]]
  eq(faded(src, 2, "jsonData", 1, "javascript"), { "catch (e)", "log(e);", "{", "}" })
  -- `let x;` too, though it does write (undefined).
  eq(
    faded(src:gsub("var jsonData", "let jsonData"), 2, "jsonData", 1, "javascript"),
    { "catch (e)", "log(e);", "{", "}" }
  )
end

T["a catch that returns controls what follows the try"] = function()
  local src = [[
function f(responseData) {
  var jsonData;
  try {
    jsonData = JSON.parse(responseData);
  } catch (e) {
    log(e);
    return "";
  }
  return jsonData.id;
}]]
  eq(faded(src, 9, "jsonData", 1, "javascript"), { "log(e);", 'return "";', "var jsonData;" })
end

T["an early return controls what follows it"] = function()
  local src = [[
function f(a, b) {
  if (!a) {
    return 0;
  }
  let r = b;
  return r;
}]]
  eq(faded(src, 6, "r", 1, "javascript"), { "return 0;" })
end

T["an arrow with an expression body"] = function()
  eq(faded("const f = (a, b) => a + 1;", 1, "a", 1, "javascript"), { "b" })
end

T["tsx: jsx expressions read"] = function()
  local src = [[
function C(props) {
  const a = props.x;
  const b = props.y;
  return <div title={a}>{a}</div>;
}]]
  eq(faded(src, 4, "a", 1, "tsx"), { "const b = props.y;" })
end

T["svelte: the script at the cursor is analyzed"] = function()
  if not vim.treesitter.language.add("svelte") then
    MiniTest.skip("no svelte parser installed")
  end
  local lines = {
    "<script>",
    "  let a = 1;",
    "  let b = 2;",
    "  console.log(a);",
    "</script>",
    "<p>{b}</p>",
  }
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "svelte"
  local result = dataflow.analyze(buf, 3, find(lines[4], "a") - 1)
  vim.api.nvim_buf_delete(buf, { force = true })
  eq(texts(result, lines), { "let b = 2;" })
end

-- A closure's own `const` isn't an outer variable: calls elsewhere don't maybe write it.
T["a closure's own locals stay its own"] = function()
  local src = [[
function f(a, b) {
  const add = (x) => { const t = x * 2; };
  const r = g(b);
  return r;
}]]
  eq(faded(src, 4, "r", 1, "javascript"), { "a", "const add = (x) => { const t = x * 2; };" })
end

return T
