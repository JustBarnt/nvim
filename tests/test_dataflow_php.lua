-- The analysis on PHP (lua/utils/dataflow/php.lua): source in, faded parts out. No editor state, so no child.
local dataflow = require("utils.dataflow")

local eq = MiniTest.expect.equality

--- Focuses on the nth occurrence of `word` on line `line` (1-based) of a PHP file and returns the faded parts as their
--- source text, sorted. nil when there is nothing to focus.
---@param src string
---@param line integer
---@param word string
---@param nth? integer
---@return string[]?
local function faded(src, line, word, nth)
  local lines = vim.split(src, "\n")
  local pattern = vim.pesc(word) .. "%f[^%w_]"
  local col, from = nil, 1
  for _ = 1, nth or 1 do
    col = assert(lines[line]:find(pattern, from), "word not on line")
    from = col + 1
  end
  local root = vim.treesitter.get_string_parser(src, "php"):parse()[1]:root()
  local result = dataflow.analyze_tree(root, src, line - 1, col - 1, "php")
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

-- Neovim bundles no PHP parser, and test runs install none: these use the one the terminal config installed in the real
-- data folder (scripts/check.ps1 passes its path, tests/minit.lua adds it). Without it, skip rather than fail.
-- language.add returns nil for a missing parser rather than raising.
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      if not vim.treesitter.language.add("php") then
        MiniTest.skip("no PHP parser installed; start the terminal Neovim once")
      end
    end,
  },
}

-- Flowistry's README demo, ported to PHP: the same four rows as for Lua.
local union = [[
<?php
function union(array &$set, array $other): bool {
    $origLen = count($set);
    foreach ($other as $el) {
        $set[] = $el;
    }
    return $origLen !== count($set);
}]]

T["union"] = MiniTest.new_set()

T["union"]["$set: keeps what reads it, fades $other and the loop header"] = function()
  eq(faded(union, 2, "$set"), { "array $other", "foreach ($other as $el)", "{", "}" })
end

T["union"]["$other: keeps the loop, the append and the return"] = function()
  eq(faded(union, 2, "$other"), { "$origLen = count($set);", "array &$set" })
end

T["union"]["$origLen: keeps $set, where it came from, and the return"] = function()
  eq(faded(union, 3, "$origLen"), { "$set[] = $el;", "array $other", "foreach ($other as $el)", "{", "}" })
end

-- count() is a known pure built-in: without that, `$origLen = count($set)` would count as changing $set and stay.
T["union"]["count($set) in the return: keeps everything that shaped $set, fades $origLen's line"] = function()
  eq(faded(union, 7, "$set"), { "$origLen = count($set);" })
end

T["nothing to focus"] = function()
  eq(faded(union, 2, "union"), nil) -- the function's name
  eq(faded("<?php\n$x = 1;", 2, "$x"), nil) -- outside a function
end

T["one scope for the whole function: a variable set in a branch is the same variable after it"] = function()
  local src = [[
<?php
function f($a) {
    if ($a) {
        $x = 1;
    } else {
        $x = 2;
    }
    return $x;
}]]
  eq(faded(src, 8, "$x"), {})
end

T["foreach with key and value"] = function()
  local src = [[
<?php
function f($items, $other) {
    $out = [];
    foreach ($items as $k => $v) {
        $out[$k] = $v;
    }
    echo $other;
    return $out;
}]]
  eq(faded(src, 2, "$items"), { "$other", "$out = [];", "echo $other;" })
end

T["a method call may change its object, a property write changes part of it"] = function()
  local src = [[
<?php
function f($list, $item, $n) {
    $list->add($item);
    $list->count = $n;
    return $list;
}]]
  -- The property write changes part of $list: the new $list still holds what add($item) put in, so it stays.
  eq(faded(src, 2, "$item"), { "$list", "$n" })
  eq(faded(src, 2, "$n"), { "$item", "$list", "$list->add($item);" })
end

T["$this is the object, shared by every method"] = function()
  local src = [[
<?php
class C {
    public function set($v, $w) {
        $this->value = $v;
        return $w;
    }
}]]
  eq(faded(src, 3, "$v"), { "$w", "return $w;" })
end

T["closures: use copies, use & may write back"] = function()
  local src = [[
<?php
function f($a, $b) {
    $total = 0;
    $add = function ($v) use (&$total, $b) { $total += $v + $b; };
    $add($a);
    return $total;
}]]
  -- $a reaches $total through the call that runs the closure.
  eq(faded(src, 2, "$a"), { "$add = function ($v) use (&$total, $b) { $total += $v + $b; };", "$b", "$total = 0;" })
end

T["arrow functions read what they mention"] = function()
  local src = [[
<?php
function f($items, $rate, $unused) {
    $scaled = array_map(fn($x) => $x * $rate, $items);
    return $scaled;
}]]
  eq(faded(src, 2, "$rate"), { "$items", "$unused" })
end

T["destructuring writes every name"] = function()
  local src = [[
<?php
function f($pair) {
    [$a, $b] = $pair;
    return $b;
}]]
  eq(faded(src, 2, "$pair"), {})
end

T["an early return guards the rest"] = function()
  local src = [[
<?php
function f($a, $b) {
    if (!$a) {
        return null;
    }
    $c = $b;
    return $c;
}]]
  eq(faded(src, 6, "$c"), { "return null;" })
end

T["for: init once, condition as header, update each time"] = function()
  local src = [[
<?php
function f($n, $other) {
    $sum = 0;
    for ($i = 0; $i < $n; $i++) {
        $sum += $i;
    }
    return $sum + $other;
}]]
  -- The init doesn't depend on $n; the condition and the update do.
  eq(faded(src, 2, "$n"), { "$i = 0", "$other", "$sum = 0;" })
end

T["switch cases depend on the switch and the cases before"] = function()
  local src = [[
<?php
function f($kind, $x) {
    $r = 0;
    switch ($kind) {
        case 1: $r = $x; break;
        default: $r = 2;
    }
    return $r;
}]]
  eq(faded(src, 2, "$kind"), { "$r = 0;", "$x" })
end

T["a case depends on the switch and its own label, not the labels above"] = function()
  local src = [[
<?php
function f($kind, $px, $r) {
    switch ($kind) {
        case 1:
            $r = $px + 1;
            break;
        case 2:
            $r = $px - 1;
            break;
    }
    return $r;
}]]
  eq(faded(src, 8, "$px"), { "$r", "$r = $px + 1;", "break;", "break;", "case 1:" })
end

T["try and catch"] = function()
  local src = [[
<?php
function f($a) {
    $r = 0;
    try {
        $r = risky($a);
    } catch (Exception $e) {
        $r = -1;
    }
    return $r;
}]]
  -- Both the try and the catch replace $r, so `$r = 0` never reaches the return. The catch header stays: it decides
  -- whether `$r = -1` runs.
  eq(faded(src, 9, "$r"), { "$r = 0;" })
end

T["a catch that returns or throws controls what follows the try"] = function()
  local src = [[
<?php
function f($in) {
    $out = "";
    try {
        $data = parse($in);
    } catch (Exception $e) {
        log_it($e);
        return $out;
    }
    return $data;
}]]
  -- The return runs only when parse() didn't throw, which the catch header decides.
  eq(faded(src, 10, "$data"), { '$out = "";', "log_it($e);", "return $out;" })
  local throws = src:gsub("return %$out;", 'throw new Error("bad");')
  eq(faded(throws, 10, "$data"), { '$out = "";', "log_it($e);", 'throw new Error("bad");' })
end

return T
