-- The parts of pass 1 every language shares: units, variables, occurrences, writes, and the helpers the language rules
-- build on. A language's rules (lua/utils/dataflow/<lang>.lua) add methods to the builder; see init.lua for the passes.

---@alias utils.dataflow.Range { [1]: integer, [2]: integer, [3]: integer, [4]: integer } 0-based, end column exclusive

---@class utils.dataflow.Var
---@field name string

---@class utils.dataflow.Unit
---@field ranges utils.dataflow.Range[] what fades when the unit is outside the slice
---@field reads table<utils.dataflow.Var, true>
---@field writes table<utils.dataflow.Var, true>
---@field strong table<utils.dataflow.Var, true> writes that replace the value; the others change part of it
---@field controls utils.dataflow.Unit[] the if, loop and case headers deciding whether it runs
---@field defs table<utils.dataflow.Var, table<utils.dataflow.Unit, true>> per read variable, the writes reaching it
---@field has_call? boolean contains a call, which may run a closure

---@class utils.dataflow.Ctx
---@field into? utils.dataflow.Unit inside a closure: everything goes into this unit
---@field controls? utils.dataflow.Unit[]

---@alias utils.dataflow.Prog utils.dataflow.Item[]
---@class utils.dataflow.Item
---@field kind "unit"|"if"|"loop"|"repeat"|"block"|"try"
---@field unit? utils.dataflow.Unit
---@field header? utils.dataflow.Unit
---@field branches? { header?: utils.dataflow.Unit, body: utils.dataflow.Prog, exits?: boolean }[] if: in order; try: the catches, `exits` when one can leave (see may_leave)
---@field has_else? boolean
---@field body? utils.dataflow.Prog
---@field finally? utils.dataflow.Prog

--- What a language's rules provide (lua/utils/dataflow/<lang>.lua).
---@class utils.dataflow.Rules
---@field functions table<string, true> node types that are functions; the analysis covers the smallest around the cursor
---@field methods table<string, function> builder methods for this language
---@field variable fun(node: TSNode): TSNode? the variable node at the cursor, or nil when it isn't on one
---@field entry fun(b: utils.dataflow.Builder, fn: TSNode): utils.dataflow.Prog parameters and implicit names
---@field body fun(b: utils.dataflow.Builder, fn: TSNode): utils.dataflow.Prog

local M = {}

--- A node's range as a plain table, the shape the result's faded ranges and occurrences take: the caller turns them
--- into extmarks, and a table outlives the tree (a TSNode is only valid until the next parse).
---@param node TSNode
---@return utils.dataflow.Range
function M.range(node)
  local sr, sc, er, ec = node:range()
  return { sr, sc, er, ec }
end

--- The first unnamed child of a given type: a keyword or punctuation such as `then`, `end`, `{`.
---@param node TSNode
---@param kind string
---@param last? boolean the last such child instead of the first
---@return TSNode?
function M.keyword(node, kind, last)
  local found
  for child in node:iter_children() do
    if not child:named() and child:type() == kind then
      if not last then
        return child
      end
      found = child
    end
  end
  return found
end

--- The first named child of a type. For grammars that don't give the child a field name (a body, a condition), where
--- node:field() can't find it.
---@param node TSNode
---@param kind string
---@return TSNode?
function M.named_child(node, kind)
  for child in node:iter_children() do
    if child:named() and child:type() == kind then
      return child
    end
  end
end

--- From the start of `node` to the end of `upto` (a keyword or a child): a header such as `if x then` or `while ($x)`.
---@param node TSNode
---@param upto TSNode?
---@return utils.dataflow.Range
function M.span(node, upto)
  local sr, sc = node:range()
  local _, _, er, ec = (upto or node):range()
  return { sr, sc, er, ec }
end

--- A new set with the keys of both. New, never `a` changed: the sets passed here are shared (one state flows into
--- several branches), and changing one in place would change it for the others too.
---@param a table
---@param b table?
---@return table
function M.union(a, b)
  local out = {}
  for k in pairs(a) do
    out[k] = true
  end
  for k in pairs(b or {}) do
    out[k] = true
  end
  return out
end

--- A controls list with more headers on the end, as a new list: the statements inside an if get the outer list plus
--- the if's header, while the statements after it keep the outer list as it was. nil headers are skipped, so a rule
--- can pass an optional one (an else with no condition) without checking.
---@param list utils.dataflow.Unit[]?
---@param ... utils.dataflow.Unit?
---@return utils.dataflow.Unit[]
function M.with(list, ...)
  local out = vim.list_slice(list or {})
  for i = 1, select("#", ...) do
    local u = select(i, ...)
    if u then
      table.insert(out, u)
    end
  end
  return out
end

--- Iterates the named children of a node, comments left out; nothing for nil.
---@param node TSNode?
---@return fun(): TSNode?
function M.statements(node)
  if not node then
    return function() end
  end
  local iter = node:iter_children()
  return function()
    while true do
      local child = iter()
      if not child then
        return nil
      end
      if child:named() and child:type() ~= "comment" then
        return child
      end
    end
  end
end

--- True when an exit is anywhere in the code, nested functions left out. A break in a loop inside it counts too: rare,
--- and it only keeps code bright.
---@param node TSNode?
---@param exits table<string, true> node types that leave: return, break, throw...
---@param functions table<string, true> the language's function node types
---@return boolean
function M.may_leave(node, exits, functions)
  if not node then
    return false
  end
  if exits[node:type()] then
    return true
  end
  for child in node:iter_children() do
    if child:named() and not functions[child:type()] and M.may_leave(child, exits, functions) then
      return true
    end
  end
  return false
end

------------------------------------------------------------------------------------------------------------------------

---@class utils.dataflow.Builder
---@field source integer|string
---@field rules utils.dataflow.Rules
---@field units utils.dataflow.Unit[]
---@field scopes table<string, utils.dataflow.Var>[]
---@field outer table<string, utils.dataflow.Var> names from outside the function: globals, upvalues, $this
---@field var_of table<integer, utils.dataflow.Var> variable node id to its variable
---@field unit_of table<integer, utils.dataflow.Unit> variable node id to the unit it appears in
---@field write_site table<integer, true> variable node ids that are written there
---@field whole_var table<integer, true> variable node ids that stand for the whole variable: a declaration without a value
---@field occurrences table<utils.dataflow.Var, TSNode[]>
---@field closure_writes table<utils.dataflow.Var, true> outer variables some closure in the function may write
---@field has_goto boolean
local Builder = {}

--- A builder for one analysis. Methods are looked up in the language's rules first, then the shared Builder: a
--- language can replace a shared method (how it declares, how it walks a statement) without the core knowing.
---@param source integer|string the buffer, or the text the tree was parsed from (the tests parse strings)
---@param rules utils.dataflow.Rules
---@return utils.dataflow.Builder
function M.builder(source, rules)
  return setmetatable({
    source = source,
    rules = rules,
    units = {},
    scopes = {},
    outer = {},
    var_of = {},
    unit_of = {},
    write_site = {},
    whole_var = {},
    occurrences = {},
    closure_writes = {},
    has_goto = false,
  }, {
    __index = function(_, k)
      return rules.methods[k] or Builder[k]
    end,
  })
end

--- A new unit: the smallest piece that fades or stays as one (a statement, a parameter, a loop header). Ranges
--- rather than one node, because a unit can be scattered: an if's header is `if x then`, without its body.
---@param ranges utils.dataflow.Range[]
---@param controls utils.dataflow.Unit[]
---@return utils.dataflow.Unit
function Builder:unit(ranges, controls)
  local u = { ranges = ranges, reads = {}, writes = {}, strong = {}, controls = controls, defs = {} }
  table.insert(self.units, u)
  return u
end

--- A unit for a statement, or the closure's unit when inside one.
---@param ctx utils.dataflow.Ctx
---@param ranges utils.dataflow.Range[]
---@return utils.dataflow.Unit
function Builder:stmt_unit(ctx, ranges)
  return ctx.into or self:unit(ranges, ctx.controls or {})
end

--- Opens a block scope. Names are resolved while walking, so the rules push and pop as they enter and leave blocks:
--- a name declared inside a block is a different variable from one of the same name outside it.
function Builder:push()
  table.insert(self.scopes, {})
end

--- Closes the innermost block scope (see push).
function Builder:pop()
  table.remove(self.scopes)
end

--- A node's text: what names are compared by. From the builder's source, so it works for a buffer and for the text
--- of an injected language alike.
---@param node TSNode
---@return string
function Builder:text(node)
  return vim.treesitter.get_node_text(node, self.source)
end

--- The variable a name means here: the innermost scope that has it, else a name from outside the function.
---@param name string
---@return utils.dataflow.Var
function Builder:lookup(name)
  for i = #self.scopes, 1, -1 do
    local var = self.scopes[i][name]
    if var then
      return var
    end
  end
  return self:outer_var(name)
end

--- The variable for a name declared outside the function (a global, an upvalue, $this), one per name: every use
--- of it in the function must be the same variable for its writes to reach its reads.
---@param name string
---@return utils.dataflow.Var
function Builder:outer_var(name)
  self.outer[name] = self.outer[name] or { name = name }
  return self.outer[name]
end

--- Records that a variable appears at `node`, in unit `u`: the cursor is later matched against these by node id, to
--- know which variable it is on, which unit to slice from, and whether that spot writes or reads.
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

--- A read of the variable at `node`.
---@param node TSNode
---@param u utils.dataflow.Unit
---@return utils.dataflow.Var
function Builder:read(node, u)
  local var = self:lookup(self:text(node))
  self:occur(node, var, u, false)
  u.reads[var] = true
  return var
end

--- Declares a new variable in the innermost scope: written by `u`, replacing any value.
---@param node TSNode
---@param u utils.dataflow.Unit
---@return utils.dataflow.Var
function Builder:declare(node, u)
  local var = { name = self:text(node) }
  self.scopes[#self.scopes][var.name] = var
  self:occur(node, var, u, true)
  u.writes[var] = true
  u.strong[var] = true
  return var
end

--- A whole-value write to an existing variable: `x = ...`.
---@param node TSNode
---@param u utils.dataflow.Unit
---@return utils.dataflow.Var
function Builder:assign(node, u)
  local var = self:lookup(self:text(node))
  self:occur(node, var, u, true)
  u.writes[var] = true
  u.strong[var] = true
  return var
end

--- A partial write: a field of the variable changes, or a call may change it. The old value still flows into the new
--- one, so the unit reads it too.
---@param var utils.dataflow.Var?
---@param u utils.dataflow.Unit
function M.touch(var, u)
  if var then
    u.writes[var] = true
    u.reads[var] = true
  end
end

--- A partial write through the variable node at `root`, which the expression walk has already read.
---@param root TSNode?
---@param u utils.dataflow.Unit
---@param site? boolean the cursor on it counts as a write (an assignment target), not a read (a call argument)
function Builder:touch_node(root, u, site)
  if root then
    if site then
      self.write_site[root:id()] = true
    end
    M.touch(self.var_of[root:id()], u)
  end
end

--- The closure's own variables among what it wrote: those not visible outside it. Asked this way round because its
--- block scopes are closed by the time it is done, so its locals can't be listed from self.scopes.
---@param u utils.dataflow.Unit
---@param outer integer how many scopes were open outside the closure
---@return table<utils.dataflow.Var, true>
function Builder:closure_locals(u, outer)
  local locals = {}
  for var in pairs(u.writes) do
    local visible = self.outer[var.name] == var
    for i = 1, math.min(outer, #self.scopes) do
      visible = visible or self.scopes[i][var.name] == var
    end
    if not visible then
      locals[var] = true
    end
  end
  return locals
end

--- After a closure was walked into `u`: its writes to outer variables only maybe happen (it runs later, or never), and
--- any call in the function may be the one running it (see calls_run_closures).
---@param u utils.dataflow.Unit
---@param before table<utils.dataflow.Var, true> u.writes before the closure
---@param locals table<utils.dataflow.Var, true> the closure's own variables
function Builder:closure_done(u, before, locals)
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
        M.touch(var, u)
      end
    end
  end
end

--- The context for the statements after an early exit (`if not x then return end`): whether they run depends on that
--- condition, the same as for statements inside an if. After a try, each catch that can leave decides it the same way:
--- what follows runs only when nothing was caught there.
---@param ctx utils.dataflow.Ctx
---@param item utils.dataflow.Item
---@return utils.dataflow.Ctx
function Builder:after_exit(ctx, item)
  if item.kind == "if" and item.header then
    return { into = ctx.into, controls = M.with(ctx.controls, item.header) }
  elseif item.kind == "try" then
    local controls = ctx.controls
    for _, catch in ipairs(item.branches) do
      if catch.exits and catch.header then
        controls = M.with(controls, catch.header)
      end
    end
    return { into = ctx.into, controls = controls }
  end
  return ctx
end

return M
