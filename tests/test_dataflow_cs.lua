-- The analysis on C# (lua/utils/dataflow/cs.lua): source in, faded parts out. No editor state, so no child.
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
  local pattern = "%f[%w_]" .. vim.pesc(word) .. "%f[^%w_]"
  local col, from = nil, 1
  for _ = 1, nth or 1 do
    col = assert(lines[line]:find(pattern, from), "word not on line")
    from = col + 1
  end
  local root = vim.treesitter.get_string_parser(src, "c_sharp"):parse()[1]:root()
  local result = dataflow.analyze_tree(root, src, line - 1, col - 1, "c_sharp")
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

-- Neovim bundles no C# parser, and test runs install none: these use the one the terminal config installed in the real
-- data folder (scripts/check.ps1 passes its path, tests/minit.lua adds it). Without it, skip rather than fail.
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      if not vim.treesitter.language.add("c_sharp") then
        MiniTest.skip("no C# parser installed; start the terminal Neovim once")
      end
    end,
  },
}

-- Flowistry's README demo, ported to C#: the same four rows as for Lua and PHP.
local union = [[
class Sets {
    static bool Union(HashSet<int> set, HashSet<int> other) {
        var origLen = set.Count;
        foreach (var el in other) {
            set.Add(el);
        }
        return origLen != set.Count;
    }
}]]

T["union"] = MiniTest.new_set()

T["union"]["set: keeps what reads it, fades other and the loop header"] = function()
  eq(faded(union, 2, "set"), { "HashSet<int> other", "foreach (var el in other)", "{", "}" })
end

T["union"]["other: keeps the loop, the Add and the return"] = function()
  eq(faded(union, 2, "other"), { "HashSet<int> set", "var origLen = set.Count;" })
end

T["union"]["origLen: keeps set, where it came from, and the return"] = function()
  eq(faded(union, 3, "origLen"), { "HashSet<int> other", "foreach (var el in other)", "set.Add(el);", "{", "}" })
end

T["union"]["set.Count in the return: keeps everything that shaped set, fades origLen's line"] = function()
  eq(faded(union, 7, "set"), { "var origLen = set.Count;" })
end

T["nothing to focus"] = function()
  eq(faded(union, 2, "Union"), nil) -- the method's name
  eq(faded(union, 2, "HashSet"), nil) -- a type
  eq(faded(union, 5, "Add"), nil) -- a method name
end

T["block scopes: an inner declaration shadows nothing outside its block"] = function()
  local src = [[
class C {
    int F(int a, int b) {
        int r = a;
        {
            int t = b;
            r += t;
        }
        return r;
    }
}]]
  eq(faded(src, 2, "a"), { "int b", "int t = b;" })
end

T["fields: a bare name and this.name are the same field"] = function()
  local src = [[
class C {
    int total;
    int Add(int v, int w) {
        this.total = v;
        return total + w;
    }
}]]
  eq(faded(src, 3, "v"), { "int w" })
  eq(faded(src, 5, "total"), { "int w" })
end

T["out writes, ref maybe writes"] = function()
  local src = [[
class C {
    int F(string s, int fallback, int other) {
        int.TryParse(s, out var n);
        Bump(ref fallback);
        return n + fallback;
    }
}]]
  -- s reaches n through the out argument; fallback and other don't depend on s.
  eq(faded(src, 2, "s"), { "Bump(ref fallback);", "int fallback", "int other" })
end

T["a method call may change its object; a pure query doesn't"] = function()
  local src = [[
class C {
    List<int> F(List<int> list, int item, int other) {
        var has = list.Contains(other);
        list.Add(item);
        return list;
    }
}]]
  eq(faded(src, 2, "item"), { "List<int> list", "int other", "var has = list.Contains(other);" })
end

T["lambdas capture by reference"] = function()
  local src = [[
class C {
    int F(int[] xs, int k) {
        int total = 0;
        Action<int> add = x => total += x * k;
        foreach (var x in xs) add(x);
        return total;
    }
}]]
  eq(faded(src, 2, "k"), { "foreach (var x in xs)", "int total = 0;", "int[] xs" })
end

T["object initializers name properties, not variables"] = function()
  local src = [[
class C {
    P F(string name, int age) {
        var p = new P { Name = name, Age = 3 };
        return p;
    }
}]]
  eq(faded(src, 2, "name"), { "int age" })
end

T["pattern variables"] = function()
  local src = [[
class C {
    int F(object o, int other) {
        if (o is int n) {
            return n;
        }
        return other;
    }
}]]
  -- `return other;` comes after the if: nothing about n reaches it.
  eq(faded(src, 4, "n"), { "int other", "return other;" })
end

T["switch sections depend on the switch and the sections before"] = function()
  local src = [[
class C {
    int F(int kind, int x) {
        int r = 0;
        switch (kind) {
            case 1:
                r = x;
                break;
            default:
                r = 2;
                break;
        }
        return r;
    }
}]]
  eq(faded(src, 2, "kind"), { "int r = 0;", "int x" })
end

T["a section depends on the switch and its own label, not the labels above"] = function()
  local src = [[
class C {
    int F(int kind, int px, int r) {
        switch (kind) {
            case 1:
                r = px + 1;
                break;
            case 2:
                r = px - 1;
                break;
        }
        return r;
    }
}]]
  eq(faded(src, 8, "px"), { "break;", "break;", "case 1:", "int r", "r = px + 1;" })
end

T["for, try and an early return"] = function()
  local src = [[
class C {
    int F(int n, string path) {
        if (n < 0) {
            return 0;
        }
        int sum = 0;
        for (int i = 0; i < n; i++) {
            sum += i;
        }
        try {
            sum += Read(path);
        } catch (Exception e) {
            sum = -1;
        }
        return sum;
    }
}]]
  -- Cursor on path: Read(path) feeds sum and the return reads it. The catch doesn't depend on path, so it fades with
  -- its `sum = -1`; so do the guard, the loop and their braces. The try's own braces belong to nothing and stay.
  eq(faded(src, 2, "path"), {
    "catch (Exception e)",
    "for",
    "i < n",
    "i++",
    "if (n < 0)",
    "int i = 0",
    "int n",
    "int sum = 0;",
    "return 0;",
    "sum += i;",
    "sum = -1;",
    "{",
    "{",
    "{",
    "}",
    "}",
    "}",
  })
end

T["a catch that returns controls what follows the try"] = function()
  local src = [[
class C {
    int F(string path) {
        int fallback = 0;
        try {
            var n = Read(path);
            Use(n);
        } catch (Exception e) {
            Log(e);
            return fallback;
        }
        return Check(path);
    }
}]]
  -- The last return runs only when nothing was caught, which the catch header decides. Use(n) neither feeds nor reads
  -- path.
  eq(faded(src, 11, "path"), { "Log(e);", "Use(n);", "int fallback = 0;", "return fallback;" })
end

-- A lambda's own local isn't an outer variable: calls elsewhere don't maybe write it.
T["a lambda's own locals stay its own"] = function()
  local src = [[
class C {
    int F(int a, int b) {
        Action<int> add = x => { var t = x * 2; };
        var r = G(b);
        return r;
    }
}]]
  eq(faded(src, 5, "r"), { "Action<int> add = x => { var t = x * 2; };", "int a" })
end

return T
