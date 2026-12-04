-- Information flow inside one Lua function: which parts of it feed the value under the cursor, or are fed by it.
-- Treesitter only, no language server. Spec: https://claude.ai/artifact/K8V3w8KkQzvuAWqZnXkDKT
-- Where the rules can't tell (a call that may change its arguments, a goto), they keep code bright: showing an extra
-- statement is better than hiding a real flow.
--
-- Three passes over the function around the cursor:
--   1. build: split it into units (parameters, statements, loop and if headers), resolve every name to a variable,
--      and note what each unit reads and writes;
--   2. flow: reaching definitions, in program order, with loops run until nothing changes;
--   3. slice: from the cursor, backward through what fed it and forward through what it feeds.

---@class utils.dataflow
local M = {}

---@alias utils.dataflow.Range { [1]: integer, [2]: integer, [3]: integer, [4]: integer } 0-based, end column exclusive

---@class utils.dataflow.Var
---@field name string

---@class utils.dataflow.Unit
---@field ranges utils.dataflow.Range[] what fades when the unit is outside the slice
---@field reads table<utils.dataflow.Var, true>
---@field writes table<utils.dataflow.Var, true>
---@field strong table<utils.dataflow.Var, true> writes that replace the value; the others change part of it
---@field controls utils.dataflow.Unit[] the if, loop and elseif headers deciding whether it runs
---@field defs table<utils.dataflow.Var, table<utils.dataflow.Unit, true>> per read variable, the writes reaching it
---@field has_call? boolean contains a function call

---@class utils.dataflow.Result
---@field faded utils.dataflow.Range[] units outside the slice
---@field occurrences utils.dataflow.Range[] every place the variable under the cursor appears in the function

local FUNCTIONS = { function_declaration = true, function_definition = true }
local LOOPS = { while_statement = true, for_statement = true, repeat_statement = true }

---@param node TSNode
---@return utils.dataflow.Range
local function range(node)
  local sr, sc, er, ec = node:range()
  return { sr, sc, er, ec }
end

--- The first unnamed child of a given type: a keyword such as `then`, `do`, `end`.
---@param node TSNode
---@param kind string
---@return TSNode?
local function keyword(node, kind)
  for child in node:iter_children() do
    if not child:named() and child:type() == kind then
      return child
    end
  end
end

---@param node TSNode
---@param kind string
---@return TSNode?
local function named_child(node, kind)
  for child in node:iter_children() do
    if child:named() and child:type() == kind then
      return child
    end
  end
end

--- From the start of `node` to the end of its keyword `kind`: a header such as `if x then` or `for k in t do`.
---@param node TSNode
---@param kind string
---@return utils.dataflow.Range
local function head(node, kind)
  local sr, sc = node:range()
  local kw = keyword(node, kind)
  local _, _, er, ec = (kw or node):range()
  return { sr, sc, er, ec }
end

---@param a table
---@param b table?
---@return table
local function union(a, b)
  local out = {}
  for k in pairs(a) do
    out[k] = true
  end
  for k in pairs(b or {}) do
    out[k] = true
  end
  return out
end

---@param t table
---@return integer
local function size(t)
  local n = 0
  for _ in pairs(t) do
    n = n + 1
  end
  return n
end

------------------------------------------------------------------------------------------------------------------------
-- Pass 1: units, names, reads and writes
------------------------------------------------------------------------------------------------------------------------

---@class utils.dataflow.Builder
---@field source integer|string
---@field units utils.dataflow.Unit[]
---@field scopes table<string, utils.dataflow.Var>[]
---@field outer table<string, utils.dataflow.Var> names from outside the function: globals and upvalues
---@field var_of table<integer, utils.dataflow.Var> identifier node id to its variable
---@field unit_of table<integer, utils.dataflow.Unit> identifier node id to the unit it appears in
---@field write_site table<integer, true> identifier node ids that are written there
---@field occurrences table<utils.dataflow.Var, TSNode[]>
---@field closure_writes table<utils.dataflow.Var, true> outer variables some closure in the function assigns
---@field has_goto boolean
local Builder = {}
Builder.__index = Builder

---@param source integer|string
---@return utils.dataflow.Builder
function Builder.new(source)
  return setmetatable({
    source = source,
    units = {},
    scopes = {},
    outer = {},
    var_of = {},
    unit_of = {},
    write_site = {},
    occurrences = {},
    closure_writes = {},
    has_goto = false,
  }, Builder)
end

---@param ranges utils.dataflow.Range[]
---@param controls utils.dataflow.Unit[]
---@return utils.dataflow.Unit
function Builder:unit(ranges, controls)
  local u = { ranges = ranges, reads = {}, writes = {}, strong = {}, controls = controls, defs = {} }
  table.insert(self.units, u)
  return u
end

function Builder:push()
  table.insert(self.scopes, {})
end

function Builder:pop()
  table.remove(self.scopes)
end

---@param name string
---@return utils.dataflow.Var
function Builder:lookup(name)
  for i = #self.scopes, 1, -1 do
    local var = self.scopes[i][name]
    if var then
      return var
    end
  end
  self.outer[name] = self.outer[name] or { name = name }
  return self.outer[name]
end

---@param node TSNode
---@param var utils.dataflow.Var
---@param u utils.dataflow.Unit
---@param write boolean
function Builder:occur(node, var, u, write)
  self.var_of[node:id()] = var
  self.unit_of[node:id()] = u
  if write then
    self.write_site[node:id()] = true
  end
  self.occurrences[var] = self.occurrences[var] or {}
  table.insert(self.occurrences[var], node)
end

--- Declares a new local in the innermost scope: written by `u`, replacing any value.
---@param node TSNode identifier
---@param u utils.dataflow.Unit
---@return utils.dataflow.Var
function Builder:declare(node, u)
  local name = vim.treesitter.get_node_text(node, self.source)
  local var = { name = name }
  self.scopes[#self.scopes][name] = var
  self:occur(node, var, u, true)
  u.writes[var] = true
  u.strong[var] = true
  return var
end

--- A whole-value write to an existing variable: `x = ...`.
---@param node TSNode identifier
---@param u utils.dataflow.Unit
function Builder:assign(node, u)
  local var = self:lookup(vim.treesitter.get_node_text(node, self.source))
  self:occur(node, var, u, true)
  u.writes[var] = true
  u.strong[var] = true
end

--- A partial write: a field of the variable changes, or a call may change it. The old value still flows into the new
--- one, so the unit reads it too.
---@param var utils.dataflow.Var
---@param u utils.dataflow.Unit
local function touch(var, u)
  u.writes[var] = true
  u.reads[var] = true
end

--- The variable an expression is rooted in: `t` for `t`, `t.a.b`, `t[i]`, `t:m`; nil for anything else.
---@param node TSNode
---@return TSNode?
local function base(node)
  local kind = node:type()
  if kind == "identifier" then
    return node
  elseif kind == "dot_index_expression" or kind == "bracket_index_expression" or kind == "method_index_expression" then
    local tbl = node:field("table")[1]
    return tbl and base(tbl)
  elseif kind == "parenthesized_expression" then
    local inner = node:named_child(0)
    return inner and base(inner)
  end
end

--- Reads in an expression, into `u`. Calls count as possibly changing every argument and the receiver.
---@param node TSNode? nil when the tree has no such part (a condition still being typed)
---@param u utils.dataflow.Unit
function Builder:expr(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" then
    local var = self:lookup(vim.treesitter.get_node_text(node, self.source))
    self:occur(node, var, u, false)
    u.reads[var] = true
  elseif kind == "vararg_expression" then
    u.reads[self:lookup("...")] = true
  elseif kind == "dot_index_expression" or kind == "method_index_expression" then
    -- `field` and `method` are names, not variables.
    self:expr(node:field("table")[1], u)
  elseif kind == "bracket_index_expression" then
    self:expr(node:field("table")[1], u)
    self:expr(node:field("field")[1], u)
  elseif kind == "function_call" then
    u.has_call = true
    local callee = node:field("name")[1]
    self:expr(callee, u)
    local args = node:field("arguments")[1]
    if args then
      self:expr(args, u)
      for arg in args:iter_children() do
        local root = arg:named() and base(arg)
        if root then
          touch(self.var_of[root:id()], u)
        end
      end
    end
    if callee:type() == "method_index_expression" then
      local root = base(callee)
      if root then
        touch(self.var_of[root:id()], u)
      end
    end
  elseif kind == "field" then
    -- In a table constructor `{ name = value }` the name is a key, not a variable; `[key] = value` reads both.
    local key, value = node:field("name")[1], node:field("value")[1]
    if key and key:type() ~= "identifier" then
      self:expr(key, u)
    end
    if value then
      self:expr(value, u)
    end
  elseif FUNCTIONS[kind] then
    self:closure(node, u)
  else
    for child in node:iter_children() do
      if child:named() then
        self:expr(child, u)
      end
    end
  end
end

--- A function inside the one being analyzed. It may run later or never; its reads and writes of outer variables count
--- where it is written, in `u`, and its own locals stay its own.
---@param node TSNode function_declaration or function_definition
---@param u utils.dataflow.Unit
function Builder:closure(node, u)
  local before = union(u.writes)
  local outer = #self.scopes
  self:push()
  local params = node:field("parameters")[1]
  if params then
    for p in params:iter_children() do
      if p:type() == "identifier" then
        self:declare(p, u)
      elseif p:type() == "vararg_expression" then
        self.scopes[#self.scopes]["..."] = { name = "..." }
      end
    end
  end
  local name = node:field("name")[1]
  if name and name:type() == "method_index_expression" then
    self.scopes[#self.scopes].self = { name = "self" }
  end
  local body = node:field("body")[1]
  if body then
    self:block(body, { into = u })
  end
  local locals = {}
  for i = outer + 1, #self.scopes do
    for _, var in pairs(self.scopes[i]) do
      locals[var] = true
    end
  end
  self:pop()
  -- The closure may run any number of times, or never: its writes to outer variables only maybe change them. And it
  -- runs when called, so every call in the function counts as maybe writing them (see Builder:calls_run_closures).
  for var in pairs(u.writes) do
    if not before[var] and not locals[var] then
      u.strong[var] = nil
      u.reads[var] = true
      self.closure_writes[var] = true
    end
  end
end

--- Any call might run a closure that writes an outer variable, so each unit with a call maybe writes all of them, from
--- what the call reads. Run after pass 1, once every closure is known.
function Builder:calls_run_closures()
  for _, u in ipairs(self.units) do
    if u.has_call then
      for var in pairs(self.closure_writes) do
        touch(var, u)
      end
    end
  end
end

---@class utils.dataflow.Ctx
---@field into? utils.dataflow.Unit inside a closure: everything goes into this unit
---@field controls? utils.dataflow.Unit[]

--- A unit for a statement, or the closure's unit when inside one.
---@param ctx utils.dataflow.Ctx
---@param ranges utils.dataflow.Range[]
---@return utils.dataflow.Unit
function Builder:stmt_unit(ctx, ranges)
  return ctx.into or self:unit(ranges, ctx.controls or {})
end

---@param list utils.dataflow.Unit[]
---@param ... utils.dataflow.Unit
---@return utils.dataflow.Unit[]
local function with(list, ...)
  local out = vim.list_slice(list or {})
  for _, u in ipairs { ... } do
    table.insert(out, u)
  end
  return out
end

local EXITS = { return_statement = true, break_statement = true, goto_statement = true }

--- True when a branch of the if statement can leave the enclosing block: a return, break or goto directly in one of
--- its branches.
---@param node TSNode if_statement
---@return boolean
local function exits(node)
  for child in node:iter_children() do
    local kind = child:type()
    local block = kind == "block" and child
      or (kind == "elseif_statement" and child:field("consequence")[1])
      or (kind == "else_statement" and child:field("body")[1])
    for stmt in (block and block:iter_children() or function() end) do
      if EXITS[stmt:type()] then
        return true
      end
    end
  end
  return false
end

---@alias utils.dataflow.Prog utils.dataflow.Item[]
---@class utils.dataflow.Item
---@field kind "unit"|"if"|"loop"|"repeat"|"block"
---@field unit? utils.dataflow.Unit
---@field header? utils.dataflow.Unit
---@field branches? { header?: utils.dataflow.Unit, body: utils.dataflow.Prog }[]
---@field has_else? boolean
---@field body? utils.dataflow.Prog

--- The statements of a block, in a new scope. Returns the program structure for pass 2.
---@param node TSNode? block; nil for an empty one (`if x then end` has no block node)
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Prog
function Builder:block(node, ctx)
  local prog = {}
  if not node then
    return prog
  end
  self:push()
  for child in node:iter_children() do
    if child:named() and child:type() ~= "comment" then
      local item = self:statement(child, ctx)
      if item then
        table.insert(prog, item)
        -- `if not x then return end`: whether the rest of the block runs depends on that condition, the same as
        -- for statements inside an if.
        if item.kind == "if" and item.header and exits(child) then
          ctx = { into = ctx.into, controls = with(ctx.controls, item.header) }
        end
      end
    end
  end
  self:pop()
  return prog
end

---@param node TSNode
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item?
function Builder:statement(node, ctx)
  local kind = node:type()

  if kind == "variable_declaration" then
    local u = self:stmt_unit(ctx, { range(node) })
    local assign = named_child(node, "assignment_statement")
    local names = named_child(assign or node, "variable_list")
    local values = assign and named_child(assign, "expression_list")
    -- Values first: `local x = x` reads the outer x.
    if values then
      self:expr(values, u)
    end
    if names then
      for n in names:iter_children() do
        if n:type() == "identifier" then
          self:declare(n, u)
        end
      end
    end
    return { kind = "unit", unit = u }
  elseif kind == "assignment_statement" then
    local u = self:stmt_unit(ctx, { range(node) })
    local values = named_child(node, "expression_list")
    if values then
      self:expr(values, u)
    end
    local targets = named_child(node, "variable_list")
    for target in (targets and targets:iter_children() or function() end) do
      if target:type() == "identifier" then
        self:assign(target, u)
      elseif target:named() then
        -- t.k = v, t[i] = v: part of t changes. Index expressions are read.
        self:expr(target, u)
        local root = base(target)
        if root then
          self.write_site[root:id()] = true
          touch(self.var_of[root:id()], u)
        end
      end
    end
    return { kind = "unit", unit = u }
  elseif kind == "function_declaration" then
    local u = self:stmt_unit(ctx, { range(node) })
    local name = node:field("name")[1]
    if name and keyword(node, "local") then
      -- `local function f`: f is in scope inside its own body, for recursion.
      self:declare(name, u)
    elseif name and name:type() == "identifier" then
      self:assign(name, u)
    elseif name then
      self:expr(name, u)
      local root = base(name)
      if root then
        self.write_site[root:id()] = true
        touch(self.var_of[root:id()], u)
      end
    end
    self:closure(node, u)
    return { kind = "unit", unit = u }
  elseif kind == "function_call" or kind == "return_statement" then
    local u = self:stmt_unit(ctx, { range(node) })
    self:expr(node, u)
    return { kind = "unit", unit = u }
  elseif kind == "goto_statement" or kind == "label_statement" then
    self.has_goto = true
    return { kind = "unit", unit = self:stmt_unit(ctx, { range(node) }) }
  elseif kind == "do_statement" then
    return { kind = "block", body = self:block(node:field("body")[1], ctx) }
  elseif kind == "if_statement" then
    return self:if_statement(node, ctx)
  elseif LOOPS[kind] then
    return self:loop(node, ctx)
  end
  -- break, empty statements, anything unknown: a unit with no flow, so it fades unless something keeps it.
  return { kind = "unit", unit = self:stmt_unit(ctx, { range(node) }) }
end

---@param node TSNode if_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function Builder:if_statement(node, ctx)
  local ranges = { head(node, "then") }
  local end_kw = keyword(node, "end")
  if end_kw then
    table.insert(ranges, range(end_kw))
  end
  local header = self:stmt_unit(ctx, ranges)
  self:expr(node:field("condition")[1], header)

  local into = ctx.into
  local controls = with(ctx.controls, not into and header or nil)
  local branches = { { body = self:block(node:field("consequence")[1], { into = into, controls = controls }) } }
  local has_else = false
  for alt in node:iter_children() do
    if alt:type() == "elseif_statement" then
      local h = into or self:unit({ head(alt, "then") }, vim.list_slice(controls))
      self:expr(alt:field("condition")[1], h)
      -- Later branches run only when this condition is false, so they depend on it too.
      controls = with(controls, not into and h or nil)
      table.insert(branches, {
        header = not into and h or nil,
        body = self:block(alt:field("consequence")[1], {
          into = into,
          controls = controls,
        }),
      })
    elseif alt:type() == "else_statement" then
      has_else = true
      local else_kw = keyword(alt, "else")
      if else_kw and not into then
        table.insert(header.ranges, range(else_kw))
      end
      table.insert(branches, { body = self:block(alt:field("body")[1], { into = into, controls = controls }) })
    end
  end
  return { kind = "if", header = not into and header or nil, branches = branches, has_else = has_else }
end

---@param node TSNode while_statement, for_statement or repeat_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function Builder:loop(node, ctx)
  local kind = node:type()
  local into = ctx.into
  local ranges
  if kind == "repeat_statement" then
    local repeat_kw, until_kw = keyword(node, "repeat"), keyword(node, "until")
    local _, _, er, ec = node:range()
    ranges = { range(repeat_kw or node) }
    if until_kw then
      local sr, sc = until_kw:range()
      table.insert(ranges, { sr, sc, er, ec })
    end
  else
    ranges = { head(node, "do") }
    local end_kw = keyword(node, "end")
    if end_kw then
      table.insert(ranges, range(end_kw))
    end
  end
  local header = self:stmt_unit(ctx, ranges)
  local controls = with(ctx.controls, not into and header or nil)
  local body

  if kind == "while_statement" then
    self:expr(node:field("condition")[1], header)
    body = self:block(node:field("body")[1], { into = into, controls = controls })
  elseif kind == "repeat_statement" then
    -- The until condition sees the body's locals, so both share one scope.
    self:push()
    body = {}
    local block = node:field("body")[1]
    for child in (block and block:iter_children() or function() end) do
      if child:named() and child:type() ~= "comment" then
        table.insert(body, self:statement(child, { into = into, controls = controls }))
      end
    end
    self:expr(node:field("condition")[1], header)
    self:pop()
  else
    local clause = node:field("clause")[1]
    self:push()
    if clause and clause:type() == "for_generic_clause" then
      local values = named_child(clause, "expression_list")
      if values then
        self:expr(values, header)
      end
      local names = named_child(clause, "variable_list")
      for n in (names and names:iter_children() or function() end) do
        if n:type() == "identifier" then
          self:declare(n, header)
        end
      end
    elseif clause then
      for _, field in ipairs { "start", "end", "step" } do
        self:expr(clause:field(field)[1], header)
      end
      local name = clause:field("name")[1]
      if name then
        self:declare(name, header)
      end
    end
    body = self:block(node:field("body")[1], { into = into, controls = controls })
    self:pop()
  end
  return {
    kind = kind == "repeat_statement" and "repeat" or "loop",
    header = not into and header or nil,
    body = body,
  }
end

------------------------------------------------------------------------------------------------------------------------
-- Pass 2: reaching definitions
------------------------------------------------------------------------------------------------------------------------

---@alias utils.dataflow.State table<utils.dataflow.Var, table<utils.dataflow.Unit, true>>

---@param st utils.dataflow.State
---@return utils.dataflow.State
local function copy(st)
  local out = {}
  for var, defs in pairs(st) do
    out[var] = union(defs)
  end
  return out
end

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

---@param st utils.dataflow.State
---@return integer
local function weight(st)
  local n = 0
  for _, defs in pairs(st) do
    n = n + size(defs)
  end
  return n
end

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

--- The function the cursor is in: the smallest function_declaration or function_definition around the node.
---@param node TSNode
---@return TSNode?
local function enclosing_function(node)
  local n = node:parent()
  while n do
    if FUNCTIONS[n:type()] then
      return n
    end
    n = n:parent()
  end
end

--- Analyzes the function around (row, col). nil when there is nothing to focus: not on a variable, outside a function,
--- or on the function's own name.
---@param root TSNode root of a Lua tree
---@param source integer|string buffer or text the tree was parsed from
---@param row integer 0-based
---@param col integer 0-based
---@return utils.dataflow.Result?
function M.analyze_tree(root, source, row, col)
  local node = root:named_descendant_for_range(row, col, row, col)
  if not node or node:type() ~= "identifier" then
    return nil
  end
  local fn = enclosing_function(node)
  if not fn then
    return nil
  end

  local b = Builder.new(source)
  b:push()
  local entry = {}
  local params = fn:field("parameters")[1]
  for p in (params and params:iter_children() or function() end) do
    if p:type() == "identifier" then
      local u = b:unit({ range(p) }, {})
      b:declare(p, u)
      table.insert(entry, { kind = "unit", unit = u })
    elseif p:type() == "vararg_expression" then
      local u = b:unit({ range(p) }, {})
      local var = { name = "..." }
      b.scopes[#b.scopes]["..."] = var
      u.writes[var], u.strong[var] = true, true
      table.insert(entry, { kind = "unit", unit = u })
    end
  end
  local name = fn:field("name")[1]
  if name and name:type() == "method_index_expression" then
    -- `function M:f()` has an implicit self: a parameter with nothing to fade.
    local u = b:unit({}, {})
    local var = { name = "self" }
    b.scopes[#b.scopes].self = var
    u.writes[var], u.strong[var] = true, true
    table.insert(entry, { kind = "unit", unit = u })
  end
  local body = fn:field("body")[1]
  local prog = body and b:block(body, {}) or {}
  b:pop()
  b:calls_run_closures()

  if b.has_goto then
    flow_insensitive(b.units)
  else
    exec(vim.list_extend(entry, prog), {})
  end

  local id = node:id()
  local var, start = b.var_of[id], b.unit_of[id]
  if not var or not start then
    return nil
  end

  local slice = { [start] = true }
  local deps_of = dependents(b.units)
  if b.write_site[id] then
    -- A write: back through everything this unit computed it from, forward through the reads it reaches.
    reach(deps(start), deps, slice)
    local readers = {}
    for _, u in ipairs(b.units) do
      if u.defs[var] and u.defs[var][start] then
        table.insert(readers, u)
      end
    end
    reach(readers, function(u)
      return deps_of[u] or {}
    end, slice)
  else
    -- A read: back through the writes of this variable that reach it, forward through what this unit feeds.
    local seeds = vim.list_slice(start.controls)
    for d in pairs(start.defs[var] or {}) do
      table.insert(seeds, d)
    end
    reach(seeds, deps, slice)
    reach(deps_of[start] or {}, function(u)
      return deps_of[u] or {}
    end, slice)
  end

  local result = { faded = {}, occurrences = {} }
  for _, u in ipairs(b.units) do
    if not slice[u] then
      vim.list_extend(result.faded, u.ranges)
    end
  end
  for _, n in ipairs(b.occurrences[var] or {}) do
    table.insert(result.occurrences, range(n))
  end
  return result
end

--- True when the buffer is Lua, the one language with rules so far.
---@param buf integer
---@return boolean
function M.supports(buf)
  return vim.bo[buf].filetype == "lua"
end

--- Analyzes the buffer at a position (0-based row and column). nil when there is nothing to focus or no Lua parser.
---@param buf integer
---@param row integer
---@param col integer
---@return utils.dataflow.Result?
function M.analyze(buf, row, col)
  local ok, parser = pcall(vim.treesitter.get_parser, buf, "lua")
  if not ok or not parser then
    return nil
  end
  local tree = parser:parse()[1]
  return tree and M.analyze_tree(tree:root(), buf, row, col)
end

return M
