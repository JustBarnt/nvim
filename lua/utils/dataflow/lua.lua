-- Lua rules for the data flow analysis: what each construct reads and writes. Node names from the Lua parser bundled
-- with Neovim. A field access (`t.k`, `t[i]`, `t:m`) counts as its base variable `t`.

local core = require("utils.dataflow.core")
local range, keyword, named_child, span, union, with, statements =
  core.range, core.keyword, core.named_child, core.span, core.union, core.with, core.statements

---@type utils.dataflow.Rules
local R = { methods = {} }
---@class utils.dataflow.LuaBuilder : utils.dataflow.Builder
local B = R.methods

R.functions = { function_declaration = true, function_definition = true }
local LOOPS = { while_statement = true, for_statement = true, repeat_statement = true }
local EXITS = { return_statement = true, break_statement = true, goto_statement = true }

-- Calls known not to change their arguments. Any other call counts as maybe changing every table passed to it.
local PURE = {
  assert = true,
  error = true,
  ipairs = true,
  next = true,
  pairs = true,
  print = true,
  rawequal = true,
  rawget = true,
  rawlen = true,
  select = true,
  tonumber = true,
  tostring = true,
  type = true,
  unpack = true,
  ["table.concat"] = true,
  ["table.unpack"] = true,
  ["vim.inspect"] = true,
}
local PURE_MODULES = { "string.", "math.", "utf8." }

--- Whether a call is known not to change the tables passed to it: the names in PURE, and anything in the string,
--- math and utf8 libraries, which only take and return values. Any other call counts as maybe changing every table
--- argument, which keeps code bright when unsure.
---@param name string the called name as written: "string.format", "tostring"
---@return boolean
local function pure(name)
  if PURE[name] then
    return true
  end
  for _, prefix in ipairs(PURE_MODULES) do
    if vim.startswith(name, prefix) then
      return true
    end
  end
  return false
end

--- The variable node at the cursor: an identifier. A field's name (`k` in `t.k`) is an identifier too, but the rules
--- never record it as a variable (a field access counts as its table, `t`), so on it the analysis finds nothing and
--- focus does nothing.
---@param node TSNode
---@return TSNode?
function R.variable(node)
  return node:type() == "identifier" and node or nil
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

--- Reads in an expression, into `u`. Calls count as maybe changing every argument and the receiver.
---@param node TSNode? nil when the tree has no such part (a condition still being typed)
---@param u utils.dataflow.Unit
function B:expr(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" then
    self:read(node, u)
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
      if not pure(self:text(callee)) then
        for arg in statements(args) do
          self:touch_node(base(arg), u)
        end
      end
    end
    if callee:type() == "method_index_expression" then
      self:touch_node(base(callee), u)
    end
  elseif kind == "field" then
    -- In a table constructor `{ name = value }` the name is a key, not a variable; `[key] = value` reads both.
    local key, value = node:field("name")[1], node:field("value")[1]
    if key and key:type() ~= "identifier" then
      self:expr(key, u)
    end
    self:expr(value, u)
  elseif R.functions[kind] then
    self:closure(node, u)
  else
    for child in statements(node) do
      self:expr(child, u)
    end
  end
end

--- A function inside the one being analyzed. Its reads and writes of outer variables count where it is written, in
--- `u`; its own locals stay its own.
---@param node TSNode function_declaration or function_definition
---@param u utils.dataflow.Unit
function B:closure(node, u)
  local before = union(u.writes)
  local outer = #self.scopes
  self:push()
  for p in statements(node:field("parameters")[1]) do
    if p:type() == "identifier" then
      self:declare(p, u)
    elseif p:type() == "vararg_expression" then
      self.scopes[#self.scopes]["..."] = { name = "..." }
    end
  end
  local name = node:field("name")[1]
  if name and name:type() == "method_index_expression" then
    self.scopes[#self.scopes].self = { name = "self" }
  end
  self:block(node:field("body")[1], { into = u })
  self:pop()
  self:closure_done(u, before, self:closure_locals(u, outer))
end

--- True when a branch of the if statement can leave the enclosing block: a return, break or goto directly in it.
---@param node TSNode if_statement
---@return boolean
local function exits(node)
  for child in node:iter_children() do
    local kind = child:type()
    local block = kind == "block" and child
      or (kind == "elseif_statement" and child:field("consequence")[1])
      or (kind == "else_statement" and child:field("body")[1])
    for stmt in statements(block or nil) do
      if EXITS[stmt:type()] then
        return true
      end
    end
  end
  return false
end

--- The statements of a block, in a new scope.
---@param node TSNode? block; nil for an empty one (`if x then end` has no block node)
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Prog
function B:block(node, ctx)
  local prog = {}
  if not node then
    return prog
  end
  self:push()
  for child in statements(node) do
    local item = self:statement(child, ctx)
    table.insert(prog, item)
    if exits(child) then
      ctx = self:after_exit(ctx, item)
    end
  end
  self:pop()
  return prog
end

--- One statement. `local` reads its values before declaring its names, because `local x = x` reads the x from before;
--- an assignment to a field (`t.k = v`) changes part of `t`, so it reads `t` too. ifs, loops and `do` blocks get their
--- own shape, a goto turns off program order for the whole function, and anything else is one unit.
---@param node TSNode
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:statement(node, ctx)
  local kind = node:type()

  if kind == "variable_declaration" then
    local u = self:stmt_unit(ctx, { range(node) })
    local assign = named_child(node, "assignment_statement")
    local names = named_child(assign or node, "variable_list")
    -- Values first: `local x = x` reads the outer x.
    self:expr(assign and named_child(assign, "expression_list"), u)
    for n in statements(names) do
      if n:type() == "identifier" then
        self:declare(n, u)
      end
    end
    return { kind = "unit", unit = u }
  elseif kind == "assignment_statement" then
    local u = self:stmt_unit(ctx, { range(node) })
    self:expr(named_child(node, "expression_list"), u)
    for target in statements(named_child(node, "variable_list")) do
      if target:type() == "identifier" then
        self:assign(target, u)
      else
        -- t.k = v, t[i] = v: part of t changes. Index expressions are read.
        self:expr(target, u)
        self:touch_node(base(target), u, true)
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
      self:touch_node(base(name), u, true)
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

--- An if with its elseif chain. The header is `if ... then` and the closing `end`; each elseif has a header of its
--- own. A later branch runs only when every earlier condition was false, so it depends on all of them, not only on
--- its own: the controls grow down the chain.
---@param node TSNode if_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:if_statement(node, ctx)
  local ranges = { span(node, keyword(node, "then")) }
  local end_kw = keyword(node, "end")
  if end_kw then
    table.insert(ranges, range(end_kw))
  end
  local header = self:stmt_unit(ctx, ranges)
  self:expr(node:field("condition")[1], header)

  local into = ctx.into
  local own = not into and header or nil
  local controls = with(ctx.controls, own)
  local branches = { { body = self:block(node:field("consequence")[1], { into = into, controls = controls }) } }
  local has_else = false
  for alt in node:iter_children() do
    if alt:type() == "elseif_statement" then
      local h = into or self:unit({ span(alt, keyword(alt, "then")) }, vim.list_slice(controls))
      self:expr(alt:field("condition")[1], h)
      -- Later branches run only when this condition is false, so they depend on it too.
      controls = with(controls, not into and h or nil)
      local body = self:block(alt:field("consequence")[1], { into = into, controls = controls })
      table.insert(branches, { header = not into and h or nil, body = body })
    elseif alt:type() == "else_statement" then
      has_else = true
      local else_kw = keyword(alt, "else")
      if else_kw and own then
        table.insert(own.ranges, range(else_kw))
      end
      table.insert(branches, { body = self:block(alt:field("body")[1], { into = into, controls = controls }) })
    end
  end
  return { kind = "if", header = own, branches = branches, has_else = has_else }
end

--- while, for (numeric and generic) and repeat. A for's header reads its range or iterator and declares the loop
--- variables in a scope of their own. repeat ... until is a "repeat" (the body runs before the condition) and is the
--- one loop whose condition sees the body's locals, so body and `until` share one scope.
---@param node TSNode while_statement, for_statement or repeat_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:loop(node, ctx)
  local kind = node:type()
  local into = ctx.into
  local ranges
  if kind == "repeat_statement" then
    local repeat_kw, until_kw = keyword(node, "repeat"), keyword(node, "until")
    ranges = { range(repeat_kw or node) }
    if until_kw then
      local sr, sc = until_kw:range()
      local _, _, er, ec = node:range()
      table.insert(ranges, { sr, sc, er, ec })
    end
  else
    ranges = { span(node, keyword(node, "do")) }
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
    for child in statements(node:field("body")[1]) do
      table.insert(body, self:statement(child, { into = into, controls = controls }))
    end
    self:expr(node:field("condition")[1], header)
    self:pop()
  else
    local clause = node:field("clause")[1]
    self:push()
    if clause and clause:type() == "for_generic_clause" then
      self:expr(named_child(clause, "expression_list"), header)
      for n in statements(named_child(clause, "variable_list")) do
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
  return { kind = kind == "repeat_statement" and "repeat" or "loop", header = not into and header or nil, body = body }
end

--- Parameters, `...`, and the implicit self of `function M:f()`: written once, at the start.
---@param b utils.dataflow.LuaBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.entry(b, fn)
  local entry = {}
  local function param(ranges, name, node)
    local u = b:unit(ranges, {})
    if node then
      b:declare(node, u)
    else
      local var = { name = name }
      b.scopes[#b.scopes][name] = var
      u.writes[var], u.strong[var] = true, true
    end
    table.insert(entry, { kind = "unit", unit = u })
  end
  for p in statements(fn:field("parameters")[1]) do
    if p:type() == "identifier" then
      param({ range(p) }, nil, p)
    elseif p:type() == "vararg_expression" then
      param({ range(p) }, "...")
    end
  end
  local name = fn:field("name")[1]
  if name and name:type() == "method_index_expression" then
    -- `function M:f()`: self is a parameter with nothing to fade.
    param({}, "self")
  end
  return entry
end

--- The body's statements. Lua has no expression-bodied functions, so unlike the other languages there is no one-unit
--- case.
---@param b utils.dataflow.LuaBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.body(b, fn)
  return b:block(fn:field("body")[1], {})
end

return R
