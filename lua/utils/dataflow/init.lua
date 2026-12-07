-- Information flow inside one function: which parts of it feed the value under the cursor, or are fed by it.
-- Treesitter only, no language server. Spec: https://claude.ai/artifact/K8V3w8KkQzvuAWqZnXkDKT
-- Where the rules can't tell (a call that may change its arguments, a goto), they keep code bright: showing an extra
-- statement is better than hiding a real flow.
--
-- Three passes over the function around the cursor:
--   1. build (core.lua and the language's rules, <lang>.lua): split it into units (parameters, statements, loop and
--      if headers), resolve every name to a variable, and note what each unit reads and writes;
--   2. flow: reaching definitions, in program order, with loops run until nothing changes;
--   3. slice: from the cursor, backward through what fed it and forward through what it feeds.

local core = require("utils.dataflow.core")
local union = core.union

---@class utils.dataflow
local M = {}

---@class utils.dataflow.Result
---@field faded utils.dataflow.Range[] units outside the slice
---@field occurrences utils.dataflow.Range[] every place the variable under the cursor appears in the function

-- Treesitter language to its rules module. php_only is the same grammar without the HTML around it.
-- C shares the C++ rules: its grammar has the same node names, without classes and lambdas.
-- JavaScript, TypeScript and TSX share rules: TypeScript's grammar extends JavaScript's.
local LANGS = {
  lua = "lua",
  php = "php",
  php_only = "php",
  c_sharp = "cs",
  cpp = "cpp",
  c = "cpp",
  javascript = "js",
  typescript = "js",
  tsx = "js",
}
-- Filetypes focus mode runs in. svelte and html have no rules of their own: their scripts are analyzed through the
-- injected javascript or typescript tree at the cursor.
local FILETYPES = {
  lua = true,
  php = true,
  cs = true,
  cpp = true,
  c = true,
  javascript = true,
  javascriptreact = true,
  typescript = true,
  typescriptreact = true,
  svelte = true,
  html = true,
}

------------------------------------------------------------------------------------------------------------------------
-- Pass 2: reaching definitions
------------------------------------------------------------------------------------------------------------------------

---@alias utils.dataflow.State table<utils.dataflow.Var, table<utils.dataflow.Unit, true>>

--- A state with its own tables, for one branch to change without the other branches or the code after them seeing
--- it.
---@param st utils.dataflow.State
---@return utils.dataflow.State
local function copy(st)
  local out = {}
  for var, defs in pairs(st) do
    out[var] = union(defs)
  end
  return out
end

--- Where two paths meet (after an if, around a loop): every write that reaches the end of either path reaches the
--- code after it, so the sets are unioned per variable.
---@param a utils.dataflow.State
---@param b utils.dataflow.State
---@return utils.dataflow.State
local function merge(a, b)
  local out = copy(a)
  for var, defs in pairs(b) do
    out[var] = union(out[var] or {}, defs)
  end
  return out
end

--- How many (variable, write) pairs a state holds: exec_loop's test for "nothing changed". States around a loop only
--- grow (merge only adds), so an equal count means an equal state, and counting is cheaper than comparing.
---@param st utils.dataflow.State
---@return integer
local function weight(st)
  local n = 0
  for _, defs in pairs(st) do
    for _ in pairs(defs) do
      n = n + 1
    end
  end
  return n
end

--- One unit in program order: it notes which writes reach each variable it reads, then its own writes take effect. A
--- whole-value write (`x = ...`) replaces the writes that reached x; a partial one (`x.a = ...`, a call that may
--- change x) joins them, since the earlier value still shows through.
---@param u utils.dataflow.Unit
---@param st utils.dataflow.State
local function exec_unit(u, st)
  for var in pairs(u.reads) do
    u.defs[var] = union(u.defs[var] or {}, st[var])
  end
  for var in pairs(u.writes) do
    if u.strong[var] then
      st[var] = { [u] = true }
    else
      st[var] = union(st[var] or {}, { [u] = true })
    end
  end
end

local exec

--- Runs a loop until the state entering it stops growing. Returns the state leaving it.
---@param item utils.dataflow.Item
---@param st utils.dataflow.State
---@return utils.dataflow.State
local function exec_loop(item, st)
  local entry, leaving = st, st
  while true do
    local s = copy(entry)
    if item.kind == "repeat" then
      s = exec(item.body, s)
      if item.header then
        exec_unit(item.header, s)
      end
      leaving = s
    else
      if item.header then
        exec_unit(item.header, s)
      end
      leaving = s
      s = exec(item.body, copy(s))
    end
    local next_entry = merge(entry, s)
    if weight(next_entry) == weight(entry) then
      return leaving
    end
    entry = next_entry
  end
end

---@param prog utils.dataflow.Prog
---@param st utils.dataflow.State
---@return utils.dataflow.State
exec = function(prog, st)
  for _, item in ipairs(prog) do
    if item.kind == "unit" then
      exec_unit(item.unit, st)
    elseif item.kind == "block" then
      st = exec(item.body, st)
    elseif item.kind == "if" then
      if item.header then
        exec_unit(item.header, st)
      end
      local cur, out = st, nil
      for _, branch in ipairs(item.branches) do
        if branch.header then
          cur = copy(cur)
          exec_unit(branch.header, cur)
        end
        local s = exec(branch.body, copy(cur))
        out = out and merge(out, s) or s
      end
      st = item.has_else and out or merge(out or {}, cur)
    elseif item.kind == "try" then
      -- A catch can start anywhere in the try body: from the state before it or after it, merged.
      local after = exec(item.body, copy(st))
      local out = after
      for _, catch in ipairs(item.branches) do
        local s = merge(st, after)
        if catch.header then
          exec_unit(catch.header, s)
        end
        out = merge(out, exec(catch.body, s))
      end
      st = item.finally and exec(item.finally, out) or out
    else
      st = exec_loop(item, st)
    end
  end
  return st
end

--- With a goto, program order isn't known: every write reaches every read of its variable.
---@param units utils.dataflow.Unit[]
local function flow_insensitive(units)
  local writers = {}
  for _, u in ipairs(units) do
    for var in pairs(u.writes) do
      writers[var] = writers[var] or {}
      writers[var][u] = true
    end
  end
  for _, u in ipairs(units) do
    for var in pairs(u.reads) do
      u.defs[var] = writers[var] or {}
    end
  end
end

------------------------------------------------------------------------------------------------------------------------
-- Pass 3: the slice
------------------------------------------------------------------------------------------------------------------------

--- What a unit depends on: the headers deciding whether it runs, and every write reaching what it reads. The edges
--- the slice walks backward.
---@param u utils.dataflow.Unit
---@return utils.dataflow.Unit[]
local function deps(u)
  local out = vim.list_slice(u.controls)
  for _, defs in pairs(u.defs) do
    for d in pairs(defs) do
      table.insert(out, d)
    end
  end
  return out
end

--- deps turned around: for each unit, the units that depend on it, built once so walking forward doesn't search every
--- unit at each step.
---@param units utils.dataflow.Unit[]
---@return table<utils.dataflow.Unit, utils.dataflow.Unit[]>
local function dependents(units)
  local out = {}
  for _, u in ipairs(units) do
    for _, d in ipairs(deps(u)) do
      out[d] = out[d] or {}
      table.insert(out[d], u)
    end
  end
  return out
end

--- Adds to `into` everything reachable from the seeds by `next` (deps backward, dependents forward). A unit already in
--- `into` stops the walk there, which is also what ends the cycles a loop makes (a write in the body reaches the
--- header that feeds it).
---@param seeds utils.dataflow.Unit[]
---@param next fun(u: utils.dataflow.Unit): utils.dataflow.Unit[]
---@param into table<utils.dataflow.Unit, true>
local function reach(seeds, next, into)
  local stack = vim.list_slice(seeds)
  while #stack > 0 do
    local u = table.remove(stack)
    if not into[u] then
      into[u] = true
      vim.list_extend(stack, next(u))
    end
  end
end

------------------------------------------------------------------------------------------------------------------------

--- The rules for a Treesitter language, or nil when it has none.
---@param lang string
---@return utils.dataflow.Rules?
function M.rules(lang)
  local name = LANGS[lang]
  return name and require("utils.dataflow." .. name) or nil
end

--- Analyzes the function around (row, col). nil when there is nothing to focus: not on a variable, outside a function,
--- or on the function's own name.
---@param root TSNode
---@param source integer|string buffer or text the tree was parsed from
---@param row integer 0-based
---@param col integer 0-based
---@param lang? string Treesitter language of the tree, "lua" when nil
---@return utils.dataflow.Result?
function M.analyze_tree(root, source, row, col, lang)
  local rules = M.rules(lang or "lua")
  local at = rules and root:named_descendant_for_range(row, col, row, col)
  local node = at and rules.variable(at)
  if not rules or not node then
    return nil
  end
  local fn = node:parent()
  while fn and not rules.functions[fn:type()] do
    fn = fn:parent()
  end
  if not fn then
    return nil
  end

  local b = core.builder(source, rules)
  b:push()
  local prog = rules.entry(b, fn)
  vim.list_extend(prog, rules.body(b, fn))
  b:pop()
  b:calls_run_closures()

  if b.has_goto then
    flow_insensitive(b.units)
  else
    exec(prog, {})
  end

  local id = node:id()
  local var, start = b.var_of[id], b.unit_of[id]
  if not var or not start then
    return nil
  end

  local slice = { [start] = true }
  local deps_of = dependents(b.units)
  local function forward(u)
    return deps_of[u] or {}
  end
  --- A write: back through everything the unit computed it from, forward through the reads it reaches.
  ---@param w utils.dataflow.Unit
  local function from_write(w)
    slice[w] = true
    reach(deps(w), deps, slice)
    local readers = {}
    for _, u in ipairs(b.units) do
      if u.defs[var] and u.defs[var][w] then
        table.insert(readers, u)
      end
    end
    reach(readers, forward, slice)
  end
  if b.whole_var[id] then
    -- A declaration without a value (`var x;`) gives the cursor nothing to follow: it stands for the variable, so
    -- slice from every write of it.
    reach(start.controls, deps, slice)
    for _, u in ipairs(b.units) do
      if u.writes[var] then
        from_write(u)
      end
    end
  elseif b.write_site[id] then
    from_write(start)
  else
    -- A read: back through the writes of this variable that reach it, forward through what this unit feeds.
    local seeds = vim.list_slice(start.controls)
    for d in pairs(start.defs[var] or {}) do
      table.insert(seeds, d)
    end
    reach(seeds, deps, slice)
    reach(forward(start), forward, slice)
  end

  local result = { faded = {}, occurrences = {} }
  for _, u in ipairs(b.units) do
    if not slice[u] then
      vim.list_extend(result.faded, u.ranges)
    end
  end
  for _, n in ipairs(b.occurrences[var] or {}) do
    table.insert(result.occurrences, core.range(n))
  end
  return result
end

--- True for the filetypes with rules: Lua, PHP, C#, C++, C, JavaScript and TypeScript (with JSX), and the scripts
--- in svelte and html.
---@param buf integer
---@return boolean
function M.supports(buf)
  return FILETYPES[vim.bo[buf].filetype] == true
end

--- Analyzes the buffer at a position (0-based row and column). nil when there is nothing to focus or no parser.
--- Uses the innermost language at the position, so a <script> in svelte or html is analyzed as JavaScript.
---@param buf integer
---@param row integer
---@param col integer
---@return utils.dataflow.Result?
function M.analyze(buf, row, col)
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  if not ok or not parser then
    return nil
  end
  -- Parses the injections on this line only, so a large file with many scripts doesn't parse them all.
  parser:parse { row, row + 1 }
  local pos = { row, col, row, col }
  local ltree = parser:language_for_range(pos)
  local lang = ltree:lang()
  if not M.rules(lang) then
    return nil
  end
  local tree = ltree:tree_for_range(pos, { ignore_injections = true })
  return tree and M.analyze_tree(tree:root(), buf, row, col, lang)
end

return M
