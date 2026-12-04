-- The analysis on C++ (lua/utils/dataflow/cpp.lua): source in, faded parts out. No editor state, so no child.
local cpp = require("utils.dataflow.cpp")
local dataflow = require("utils.dataflow")

local eq = MiniTest.expect.equality

--- Focuses on the nth occurrence of `word` on line `line` (1-based) and returns the faded parts as their source text,
--- sorted. nil when there is nothing to focus.
---@param src string
---@param line integer
---@param word string
---@param nth? integer
---@param lang? string
---@return string[]?
local function faded(src, line, word, nth, lang)
  local lines = vim.split(src, "\n")
  local pattern = "%f[%w_]" .. vim.pesc(word) .. "%f[^%w_]"
  local col, from = nil, 1
  for _ = 1, nth or 1 do
    col = assert(lines[line]:find(pattern, from), "word not on line")
    from = col + 1
  end
  local root = vim.treesitter.get_string_parser(src, lang or "cpp"):parse()[1]:root()
  local result = dataflow.analyze_tree(root, src, line - 1, col - 1, lang or "cpp")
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

-- Neovim bundles a C parser but not a C++ one, and test runs install none: these use the one the terminal config
-- installed in the real data folder (scripts/check.ps1 passes its path, tests/minit.lua adds it).
local real_mutation = cpp.mutation
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      if not vim.treesitter.language.add("cpp") then
        MiniTest.skip("no C++ parser installed; start the terminal Neovim once")
      end
    end,
    post_case = function()
      cpp.mutation = real_mutation
    end,
  },
}

-- Flowistry's README demo, ported to C++ (`union` is a keyword, so `unite`): the same four rows as the others.
local unite = [[
bool unite(std::vector<int>& set, const std::vector<int>& other) {
  auto origLen = set.size();
  for (int el : other) {
    set.push_back(el);
  }
  return origLen != set.size();
}]]

T["unite"] = MiniTest.new_set()

T["unite"]["set: keeps what reads it, fades other and the loop header"] = function()
  eq(faded(unite, 1, "set"), { "const std::vector<int>& other", "for (int el : other)", "{", "}" })
end

T["unite"]["other: keeps the loop, the push_back and the return"] = function()
  eq(faded(unite, 1, "other"), { "auto origLen = set.size();", "std::vector<int>& set" })
end

T["unite"]["origLen: keeps set, where it came from, and the return"] = function()
  eq(
    faded(unite, 2, "origLen"),
    { "const std::vector<int>& other", "for (int el : other)", "set.push_back(el);", "{", "}" }
  )
end

T["unite"]["set.size() in the return: keeps everything that shaped set, fades origLen's line"] = function()
  eq(faded(unite, 6, "set"), { "auto origLen = set.size();" })
end

T["nothing to focus"] = function()
  eq(faded(unite, 1, "unite"), nil) -- the function's name
  eq(faded(unite, 4, "push_back"), nil) -- a method name
end

T["a reference points at its variable: writes through it change it"] = function()
  local src = [[
int f(int a, int b) {
  int& r = a;
  r = b;
  return a;
}]]
  -- b reaches a's return through r.
  eq(faded(src, 1, "b"), { "int a", "int& r = a;" })
end

T["a pointer points at its variable: writes through *p change it"] = function()
  local src = [[
int f(int b, int v) {
  int* p = &b;
  *p = v;
  return b;
}]]
  eq(faded(src, 1, "v"), { "int b", "int* p = &b;" })
end

T["for (auto& x : xs) writes into xs"] = function()
  local src = [[
void f(std::vector<int>& xs, int k, int other) {
  for (auto& x : xs) {
    x *= k;
  }
  print(xs);
  print(other);
}]]
  eq(faded(src, 1, "k"), { "int other", "print(other);", "std::vector<int>& xs" })
end

T["fields: a bare name and this->name are the same field"] = function()
  local src = [[
struct Box {
  int value;
  int set(int v, int w) {
    this->value = v;
    return value + w;
  }
};]]
  eq(faded(src, 3, "v"), { "int w" })
end

T["lambdas: [&] and &x may write back, copies can't"] = function()
  local src = [[
int f(int a, int k) {
  int total = 0;
  int copy = 0;
  auto add = [&total, copy](int x) { total += x * k; };
  add(a);
  return total;
}]]
  -- a reaches total through the call that runs the lambda; `copy` is captured by value, so nothing flows back.
  eq(
    faded(src, 1, "a"),
    { "auto add = [&total, copy](int x) { total += x * k; };", "int copy = 0;", "int k", "int total = 0;" }
  )
end

T["structured bindings declare every name"] = function()
  local src = [[
int f(std::pair<int, int> p, int other) {
  auto [x, y] = p;
  return y;
}]]
  eq(faded(src, 1, "p"), { "int other" })
end

T["switch, for and an early return"] = function()
  local src = [[
int f(int kind, int x, int n) {
  if (n < 0) {
    return 0;
  }
  int r = 0;
  switch (kind) {
    case 1: r = x; break;
    default: r = 2;
  }
  for (int i = 0; i < n; i++) {
    r += i;
  }
  return r;
}]]
  -- The switch writes r and the loop body reads it, so `r += i;` stays; the loop's header and init don't depend on kind.
  eq(faded(src, 1, "kind"), {
    "for",
    "i < n",
    "i++",
    "if (n < 0)",
    "int i = 0;",
    "int n",
    "int r = 0;",
    "int x",
    "return 0;",
    "{",
    "{",
    "}",
    "}",
  })
end

-- Waku's withThickness, shortened: a switch jumps to its label, so the labels above don't decide whether a case runs.
T["a case depends on the switch and its own label, not the labels above"] = function()
  local src = [[
Rect thick(Edge edge, int px, Rect rect) {
  switch (edge) {
    case Edge::Left:
      rect.right = rect.left + px;
      break;
    case Edge::Right:
      rect.left = rect.right - px;
      break;
  }
  return rect;
}]]
  eq(faded(src, 7, "px"), { "Rect rect", "break;", "break;", "case Edge::Left:", "rect.right = rect.left + px;" })
end

T["clangd's tokens"] = MiniTest.new_set()

local calls = [[
int f(int a, int b, int c) {
  bump(a);
  peek(b);
  return c;
}]]

T["clangd's tokens"]["without tokens, a call may change every argument"] = function()
  cpp.mutation = function()
    return nil
  end
  -- Focus on c's return: nothing flows into c, so both calls fade. Focus on a: bump(a) may change it, so it stays.
  eq(faded(calls, 1, "a"), { "int b", "int c", "peek(b);", "return c;" })
  eq(faded(calls, 1, "b"), { "bump(a);", "int a", "int c", "return c;" })
end

T["clangd's tokens"]["an argument clangd marks as mutated is written, an unmarked one isn't"] = function()
  local src_lines = vim.split(calls, "\n")
  cpp.mutation = function(_, node)
    local row = node:range()
    -- what clangd reports for `bump(int&)` and `peek(const int&)`
    return src_lines[row + 1]:find("bump", 1, true) ~= nil
  end
  -- a: bump(a) writes a, and whatever reads a after would follow.
  eq(faded(calls, 1, "a"), { "int b", "int c", "peek(b);", "return c;" })
  -- Focus on `b` in `int d = b`: is its value the parameter's, or what peek(b) left?
  local src2 = [[
int g(int b) {
  peek(b);
  int d = b;
  return d;
}]]
  -- Without tokens, peek(b) may have changed b, so it stays.
  cpp.mutation = function()
    return nil
  end
  eq(faded(src2, 3, "b"), {})
  -- clangd says peek takes `const int&` (no mark): b is still the parameter's value, and peek(b) fades.
  cpp.mutation = function()
    return false
  end
  eq(faded(src2, 3, "b"), { "peek(b);" })
end

T["C uses the same rules"] = function()
  if not vim.treesitter.language.add("c") then
    MiniTest.skip("no C parser")
  end
  local src = [[
int f(int *out, int v, int other) {
  *out = v;
  return other;
}]]
  -- Writing through out changes the caller's memory; nothing here reads out again, so its parameter fades too.
  eq(faded(src, 1, "v", 1, "c"), { "int *out", "int other", "return other;" })
end

T["a catch that returns controls what follows the try"] = function()
  local src = [[
int f(const char* path) {
  int fallback = 0;
  try {
    int n = read(path);
    use(n);
  } catch (const std::exception& e) {
    log(e);
    return fallback;
  }
  return check(path);
}]]
  -- The last return runs only when nothing was caught, which the catch header decides. use(n) neither feeds nor reads
  -- path.
  eq(faded(src, 10, "path"), { "int fallback = 0;", "log(e);", "return fallback;", "use(n);" })
end

-- A lambda's own local isn't an outer variable: calls elsewhere don't maybe write it. Only a by-reference lambda can
-- show it: a `[]` or `[=]` lambda's writes are all dropped as writes to copies.
T["a lambda's own locals stay its own"] = function()
  local src = [[
int f(int a, int b) {
  auto add = [&](int x) { int t = x * 2; };
  int r = g(b);
  return r;
}]]
  eq(faded(src, 4, "r"), { "auto add = [&](int x) { int t = x * 2; };", "int a" })
end

return T
