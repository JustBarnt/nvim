-- C# rules for the data flow analysis. Node names from nvim-treesitter's c_sharp parser, checked 2026-12-04.
-- Block scopes like Lua. Fields: a name the method doesn't declare, or `this.name`, is the field, a variable from
-- outside the method. Lambdas and local functions capture by reference, like Lua closures. `out` arguments are
-- writes, `ref` arguments maybe-writes. Types appear as identifiers too, so type positions are skipped.

local core = require("utils.dataflow.core")
local range, keyword, named_child, span, union, with, statements =
  core.range, core.keyword, core.named_child, core.span, core.union, core.with, core.statements

---@type utils.dataflow.Rules
local R = { methods = {} }
---@class utils.dataflow.CsBuilder : utils.dataflow.Builder
local B = R.methods

R.functions = {
  method_declaration = true,
  constructor_declaration = true,
  destructor_declaration = true,
  operator_declaration = true,
  conversion_operator_declaration = true,
  accessor_declaration = true,
  local_function_statement = true,
  lambda_expression = true,
  anonymous_method_expression = true,
}
local CLOSURES = { lambda_expression = true, anonymous_method_expression = true, local_function_statement = true }

-- Type positions: never variables.
local TYPES = {
  predefined_type = true,
  implicit_type = true,
  generic_name = true,
  qualified_name = true,
  array_type = true,
  nullable_type = true,
  pointer_type = true,
  tuple_type = true,
  ref_type = true,
  function_pointer_type = true,
  type_argument_list = true,
  type_parameter_list = true,
  type_parameter_constraints_clause = true,
  attribute_list = true,
}
local TYPE_FIELDS = { type = true, returns = true, type_arguments = true }

local EXITS = {
  return_statement = true,
  break_statement = true,
  continue_statement = true,
  goto_statement = true,
  throw_statement = true,
  yield_statement = true,
}

-- Calls known not to change their arguments or receiver: queries and conversions. Any other call counts as maybe
-- changing every variable passed to it and the object it's called on, since objects are passed by reference.
local PURE_METHODS = {}
for name in
  ([[
  All Any Average Compare CompareTo Concat Contains ContainsKey ContainsValue Count Distinct ElementAt EndsWith Equals
  Except First FirstOrDefault Format GetHashCode GetType GroupBy IndexOf Intersect IsNullOrEmpty IsNullOrWhiteSpace
  Join Last LastIndexOf LastOrDefault Max Min OrderBy OrderByDescending Parse Reverse Select SelectMany SequenceEqual
  Single SingleOrDefault Skip SkipWhile Split StartsWith Substring Sum Take TakeWhile ThenBy ToArray ToDictionary
  ToHashSet ToList ToLower ToLowerInvariant ToString ToUpper ToUpperInvariant Trim TrimEnd TrimStart TryParse Union
  Where Write WriteLine Zip
]]):gmatch("%S+")
do
  PURE_METHODS[name] = true
end
-- Static classes whose methods only read their arguments.
local PURE_TYPES = { Console = true, Convert = true, Debug = true, Enumerable = true, Math = true, Path = true }
PURE_TYPES.string = true
PURE_TYPES.String = true

--- The variable node at the cursor: an identifier, or a lambda's lone parameter written without parentheses
--- (`x` in `x => x + 1`), which the grammar gives a node type of its own (implicit_parameter). Types are identifiers
--- in C# too; on one the analysis finds no variable.
---@param node TSNode
---@return TSNode?
function R.variable(node)
  local kind = node:type()
  return (kind == "identifier" or kind == "implicit_parameter") and node or nil
end

--- The operator of an assignment or unary expression: its first unnamed child that isn't punctuation.
---@param node TSNode
---@return string
local function operator(node)
  for child in node:iter_children() do
    if not child:named() then
      return child:type()
    end
  end
  return ""
end

--- True for `this.name`: a member access whose expression field holds the unnamed `this` token.
---@param node TSNode member_access_expression
---@return boolean
local function on_this(node)
  local expr = node:field("expression")[1]
  return expr ~= nil and expr:type() == "this"
end

--- The variable an expression is rooted in: `a` for `a`, `a.b`, `a[i]`, `a?.b`; nil for anything else.
---@param node TSNode?
---@return TSNode?
local function base(node)
  if not node then
    return nil
  end
  local kind = node:type()
  if kind == "identifier" then
    return node
  elseif kind == "member_access_expression" then
    if on_this(node) then
      return node:field("name")[1]
    end
    return base(node:field("expression")[1])
  elseif kind == "element_access_expression" then
    return base(node:field("expression")[1])
  elseif kind == "conditional_access_expression" then
    return base(node:field("condition")[1])
  elseif kind == "parenthesized_expression" or kind == "argument" then
    return base(node:named_child(node:named_child_count() - 1))
  end
end

--- A field reached as `this.name`: the variable from outside the method with that name.
---@param name TSNode
---@param u utils.dataflow.Unit
---@param write boolean
function B:field(name, u, write)
  local var = self:outer_var(self:text(name))
  self:occur(name, var, u, write)
  if write then
    u.writes[var], u.strong[var] = true, true
  else
    u.reads[var] = true
  end
end

--- Reads in an expression, into `u`.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:expr(node, u)
  if not node or TYPES[node:type()] then
    return
  end
  local kind = node:type()
  if kind == "identifier" then
    self:read(node, u)
  elseif kind == "assignment_expression" then
    local left = node:field("left")[1]
    self:expr(node:field("right")[1], u)
    if operator(node) ~= "=" then
      -- `a += b`, `a ??= b`: the old value flows in.
      self:expr(left, u)
    end
    self:target(left, u)
  elseif kind == "postfix_unary_expression" or kind == "prefix_unary_expression" then
    local arg = node:named_child(0)
    local op = self:text(node):gsub("[%w_%.%s%[%]]", "")
    self:expr(arg, u)
    if op:find("++", 1, true) or op:find("--", 1, true) then
      self:target(arg, u)
    end
  elseif kind == "invocation_expression" then
    self:call(node, u)
  elseif kind == "object_creation_expression" then
    u.has_call = true
    self:arguments(node:field("arguments")[1], u, false)
    local init = named_child(node, "initializer_expression")
    for item in statements(init) do
      -- `new C { Name = value }`: Name is a property of the new object, not a variable.
      if item:type() == "assignment_expression" then
        self:expr(item:field("right")[1], u)
      else
        self:expr(item, u)
      end
    end
  elseif kind == "member_access_expression" then
    if on_this(node) then
      self:field(node:field("name")[1], u, false)
    else
      self:expr(node:field("expression")[1], u)
    end
  elseif kind == "member_binding_expression" then
    return -- `?.Name`: a member name
  elseif kind == "lambda_expression" or kind == "anonymous_method_expression" then
    self:closure(node, u)
  elseif kind == "declaration_expression" then
    -- `out var x`, `var (a, b) = ...` outside a target: declares.
    self:target(node, u)
  elseif kind:find("_pattern$") then
    self:pattern(node, u)
  else
    for child, field in node:iter_children() do
      if child:named() and not TYPE_FIELDS[field or ""] then
        self:expr(child, u)
      end
    end
  end
end

--- A pattern: `is Foo f` and `case int n` declare; constants and nested values are read.
---@param node TSNode
---@param u utils.dataflow.Unit
function B:pattern(node, u)
  for child, field in node:iter_children() do
    if child:named() and not TYPE_FIELDS[field or ""] and not TYPES[child:type()] then
      if child:type() == "identifier" and field == "name" then
        self:declare(child, u)
      elseif child:type() == "identifier" then
        self:read(child, u)
      else
        self:pattern(child, u)
      end
    end
  end
end

--- Arguments: `out x` writes x, `ref x` maybe writes it, others are read and maybe changed (objects are references),
--- unless the call is a known pure one.
---@param list TSNode?
---@param u utils.dataflow.Unit
---@param pure boolean
function B:arguments(list, u, pure)
  for arg in statements(list) do
    local value = arg:named_child(arg:named_child_count() - 1)
    if keyword(arg, "out") then
      self:target(value, u)
    else
      self:expr(value, u)
      if keyword(arg, "ref") or not pure then
        self:touch_node(base(value), u)
      end
    end
  end
end

--- A call: what it reads, and what it may change. The receiver of a method call (`list.Add(x)`) may change unless
--- the method is a known query (PURE_METHODS); a call on a static class (`Math.Max`, PURE_TYPES) has no receiver to
--- change, since the class isn't a variable. C# has no clangd-style marks, so arguments follow `out`/`ref` and the
--- same known queries (B:arguments).
---@param node TSNode invocation_expression
---@param u utils.dataflow.Unit
function B:call(node, u)
  u.has_call = true
  local fn = node:field("function")[1]
  local pure = false
  if fn and fn:type() == "member_access_expression" then
    local name, target = fn:field("name")[1], fn:field("expression")[1]
    local type_name = target and target:type() == "identifier" and self:text(target) or ""
    pure = (name and PURE_METHODS[self:text(name)]) or PURE_TYPES[type_name] or false
    -- A static class (Math.Max) isn't a variable; anything else is the receiver, which the call may change.
    if not PURE_TYPES[type_name] then
      self:expr(fn, u)
      if not pure then
        self:touch_node(base(fn), u)
      end
    end
  elseif fn and fn:type() == "identifier" then
    -- A method of this class, or a delegate variable: read either way.
    pure = PURE_METHODS[self:text(fn)] or false
    self:read(fn, u)
  else
    self:expr(fn, u)
  end
  self:arguments(node:field("arguments")[1], u, pure)
end

--- An assignment target: a variable, a field (`x` or `this.x`), part of an object (`a.b`, `a[i]`), or a
--- deconstruction `(a, b)` / `var (a, b)` / `out var x`.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:target(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" then
    self:assign(node, u)
  elseif kind == "member_access_expression" and on_this(node) then
    self:field(node:field("name")[1], u, true)
  elseif kind == "declaration_expression" then
    local name = node:field("name")[1]
    if name and name:type() == "identifier" then
      self:declare(name, u)
    else
      self:target(
        name or named_child(node, "tuple_pattern") or named_child(node, "parenthesized_variable_designation"),
        u
      )
    end
  elseif kind == "tuple_pattern" or kind == "parenthesized_variable_designation" then
    for child in statements(node) do
      if child:type() == "identifier" then
        self:declare(child, u)
      else
        self:target(child, u)
      end
    end
  elseif kind == "tuple_expression" or kind == "argument" then
    for child in statements(node) do
      self:target(child, u)
    end
  else
    -- a.b = v, a[i] = v: part of a changes; the rest of the expression is read.
    self:expr(node, u)
    self:touch_node(base(node), u, true)
  end
end

--- A lambda, anonymous method or local function inside the one being analyzed. It captures by reference: its reads and
--- writes of outer variables count where it is written, in `u`, and its writes only maybe happen.
---@param node TSNode
---@param u utils.dataflow.Unit
function B:closure(node, u)
  local before = union(u.writes)
  local outer = #self.scopes
  self:push()
  self:params(node, u)
  local body = node:field("body")[1]
  if body and body:type() == "block" then
    self:block(body, { into = u })
  elseif body then
    self:expr(body:type() == "arrow_expression_clause" and body:named_child(0) or body, u)
  end
  self:pop()
  self:closure_done(u, before, self:closure_locals(u, outer))
end

--- Declares a function's parameters into the innermost scope, written by `u`; returns one unit per parameter when
--- `u` is nil (the function being focused).
---@param fn TSNode
---@param u? utils.dataflow.Unit
---@return utils.dataflow.Prog
function B:params(fn, u)
  local entry = {}
  local function param(ranges, name)
    local pu = u or self:unit(ranges, {})
    self:declare(name, pu)
    if not u then
      table.insert(entry, { kind = "unit", unit = pu })
    end
  end
  local params = fn:field("parameters")[1]
  if params and params:type() == "implicit_parameter" then
    param({ range(params) }, params)
  else
    for p, field in (params and params:iter_children() or function() end) do
      if p:type() == "parameter" then
        local name = p:field("name")[1]
        if name then
          param({ range(p) }, name)
        end
      elseif p:type() == "identifier" and field == "name" then
        -- `params int[] rest` surfaces its name directly in the list.
        param({ range(p) }, p)
      end
    end
  end
  if fn:type() == "accessor_declaration" and not u then
    -- A setter's implicit value: a parameter with nothing to fade.
    local pu = self:unit({}, {})
    local var = { name = "value" }
    self.scopes[#self.scopes].value = var
    pu.writes[var], pu.strong[var] = true, true
    table.insert(entry, { kind = "unit", unit = pu })
  end
  return entry
end

--- The `{` and `}` of a block body, so they fade with their header.
---@param body TSNode?
---@return utils.dataflow.Range[]
local function braces(body)
  local out = {}
  if body and body:type() == "block" then
    for _, kw in ipairs { keyword(body, "{"), keyword(body, "}", true) } do
      table.insert(out, range(kw))
    end
  end
  return out
end

--- The statements of a body: a `{ }` block in its own scope, or a single statement.
---@param node TSNode?
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Prog
function B:block(node, ctx)
  local prog = {}
  if not node then
    return prog
  end
  local is_block = node:type() == "block"
  if is_block then
    self:push()
  end
  local children = is_block and statements(node)
    or (function()
      local done = false
      return function()
        if not done then
          done = true
          return node
        end
      end
    end)()
  for child in children do
    local item = self:statement(child, ctx)
    table.insert(prog, item)
    if (child:type() == "if_statement" and self:exits(child)) or child:type() == "try_statement" then
      ctx = self:after_exit(ctx, item)
    end
  end
  if is_block then
    self:pop()
  end
  return prog
end

--- True when a branch of the if can leave the enclosing block: return, break, continue, goto, throw, yield.
---@param node TSNode if_statement
---@return boolean
function B:exits(node)
  for _, field in ipairs { "consequence", "alternative" } do
    local branch = node:field(field)[1]
    if branch then
      if EXITS[branch:type()] then
        return true
      end
      for stmt in statements(branch:type() == "block" and branch or nil) do
        if EXITS[stmt:type()] then
          return true
        end
      end
    end
  end
  return false
end

--- One statement: blocks, ifs, loops, foreach, switches and trys get their own shape; `using`, `lock` and `fixed`
--- set up once and then run their body; anything else is one unit. A label turns off program order for the whole
--- method (has_goto), as in C++.
---@param node TSNode
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:statement(node, ctx)
  local kind = node:type()
  if kind == "block" then
    return { kind = "block", body = self:block(node, ctx) }
  elseif kind == "if_statement" then
    return self:if_statement(node, ctx)
  elseif kind == "while_statement" or kind == "do_statement" then
    return self:loop(node, ctx)
  elseif kind == "for_statement" then
    return self:for_loop(node, ctx)
  elseif kind == "foreach_statement" then
    return self:foreach(node, ctx)
  elseif kind == "switch_statement" then
    return self:switch(node, ctx)
  elseif kind == "try_statement" then
    return self:try(node, ctx)
  elseif kind == "labeled_statement" then
    self.has_goto = true
    local inner = node:named_child(node:named_child_count() - 1)
    return inner and inner:type() ~= "identifier" and self:statement(inner, ctx)
      or { kind = "unit", unit = self:stmt_unit(ctx, { range(node) }) }
  elseif kind == "using_statement" or kind == "lock_statement" or kind == "fixed_statement" then
    -- `using (var r = ...) { }`, `lock (o) { }`: the resource is set up once, then the body runs.
    local body = node:field("body")[1]
    local u = self:stmt_unit(ctx, vim.list_extend({ span(node, keyword(node, ")")) }, braces(body)))
    self:push()
    for child in statements(node) do
      if child ~= body then
        if child:type() == "variable_declaration" then
          self:declaration(child, u)
        else
          self:expr(child, u)
        end
      end
    end
    local prog = self:block(body, ctx)
    self:pop()
    return { kind = "block", body = vim.list_extend({ { kind = "unit", unit = u } }, prog) }
  elseif kind == "checked_statement" or kind == "unsafe_statement" then
    return { kind = "block", body = self:block(named_child(node, "block"), ctx) }
  end

  local u = self:stmt_unit(ctx, { range(node) })
  if kind == "local_declaration_statement" then
    for decl in statements(node) do
      if decl:type() == "variable_declaration" then
        self:declaration(decl, u)
      end
    end
  elseif kind == "local_function_statement" then
    -- Declared before its body, for recursion.
    local name = node:field("name")[1]
    if name then
      self:declare(name, u)
    end
    self:closure(node, u)
  elseif kind == "goto_statement" then
    self.has_goto = true
  else
    -- expression statements, return, throw, yield, and anything unknown: everything in it is read (and assigned).
    self:expr(node, u)
  end
  return { kind = "unit", unit = u }
end

--- `int a = 1, b;` or `var (x, y) = pair;`: values first, then the names.
---@param node TSNode variable_declaration
---@param u utils.dataflow.Unit
function B:declaration(node, u)
  for declarator in statements(node) do
    if declarator:type() == "variable_declarator" then
      local name = declarator:field("name")[1]
      for child in statements(declarator) do
        if child ~= name and child:type() ~= "bracketed_argument_list" then
          self:expr(child, u)
        end
      end
      if name and name:type() == "identifier" then
        self:declare(name, u)
      elseif name then
        self:target(name, u)
      end
    end
  end
end

--- An if. Its header is `if (...)` with the braces and `else`, which fade together. Unlike C++ no scope opens for
--- the condition: a pattern variable it declares (`if (x is Foo f)`) belongs to the enclosing block in C#, and is
--- used after the if as often as inside it.
---@param node TSNode if_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:if_statement(node, ctx)
  local into = ctx.into
  local consequence = node:field("consequence")[1]
  local alternative = node:field("alternative")[1]
  local ranges = vim.list_extend({ span(node, keyword(node, ")")) }, braces(consequence))
  local else_kw = keyword(node, "else")
  if else_kw then
    table.insert(ranges, range(else_kw))
    vim.list_extend(ranges, braces(alternative))
  end
  local header = self:stmt_unit(ctx, ranges)
  self:expr(node:field("condition")[1], header)
  local own = not into and header or nil
  local inner = { into = into, controls = with(ctx.controls, own) }
  local branches = { { body = self:block(consequence, inner) } }
  if alternative then
    -- `else if` is an if statement inside the else branch, so it depends on this condition too.
    table.insert(branches, { body = self:block(alternative, inner) })
  end
  return { kind = "if", header = own, branches = branches, has_else = alternative ~= nil }
end

--- while and do-while, as in C++: a do-while's header is `do` and `while (...);` at the two ends of the body, and it
--- is a "repeat", whose body runs once before the condition is read.
---@param node TSNode while_statement or do_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:loop(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local ranges
  if node:type() == "do_statement" then
    local do_kw, while_kw = keyword(node, "do"), keyword(node, "while")
    ranges = { range(do_kw or node) }
    if while_kw then
      local sr, sc = while_kw:range()
      local _, _, er, ec = node:range()
      table.insert(ranges, { sr, sc, er, ec })
    end
  else
    ranges = { span(node, keyword(node, ")")) }
  end
  vim.list_extend(ranges, braces(body))
  local header = self:stmt_unit(ctx, ranges)
  self:expr(node:field("condition")[1], header)
  local prog = self:block(body, { into = into, controls = with(ctx.controls, not into and header or nil) })
  return {
    kind = node:type() == "do_statement" and "repeat" or "loop",
    header = not into and header or nil,
    body = prog,
  }
end

--- `for (init; cond; update)`: init runs once before the loop, the condition is the header, the update runs after the
--- body each time. Their punctuation stays bright.
---@param node TSNode for_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:for_loop(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local items = {}
  self:push()
  for _, init in ipairs(node:field("initializer")) do
    local u = self:stmt_unit(ctx, { range(init) })
    if init:type() == "variable_declaration" then
      self:declaration(init, u)
    else
      self:expr(init, u)
    end
    table.insert(items, { kind = "unit", unit = u })
  end
  local ranges = { range(keyword(node, "for") or node) }
  for _, cond in ipairs(node:field("condition")) do
    table.insert(ranges, range(cond))
  end
  vim.list_extend(ranges, braces(body))
  local header = self:stmt_unit(ctx, ranges)
  for _, cond in ipairs(node:field("condition")) do
    self:expr(cond, header)
  end
  local controls = with(ctx.controls, not into and header or nil)
  local prog = self:block(body, { into = into, controls = controls })
  for _, update in ipairs(node:field("update")) do
    local u = into or self:unit({ range(update) }, vim.list_slice(controls))
    self:expr(update, u)
    table.insert(prog, { kind = "unit", unit = u })
  end
  self:pop()
  table.insert(items, { kind = "loop", header = not into and header or nil, body = prog })
  return { kind = "block", body = items }
end

--- foreach: the header reads the collection and writes the loop variable each time round, so what the body does with
--- the variable depends on the collection. The variable lives in a scope of its own; a deconstruction
--- (`foreach (var (k, v) in d)`) writes each of its names.
---@param node TSNode foreach_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:foreach(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local header = self:stmt_unit(ctx, vim.list_extend({ span(node, keyword(node, ")")) }, braces(body)))
  self:expr(node:field("right")[1], header)
  self:push()
  local left = node:field("left")[1]
  if left and left:type() == "identifier" then
    self:declare(left, header)
  else
    self:target(left, header)
  end
  local prog = self:block(body, { into = into, controls = with(ctx.controls, not into and header or nil) })
  self:pop()
  return { kind = "loop", header = not into and header or nil, body = prog }
end

--- `switch`: one branch per section.
---@param node TSNode switch_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:switch(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local ranges = { span(node, keyword(node, ")") or node:field("value")[1]) }
  for _, kw in ipairs(body and { keyword(body, "{"), keyword(body, "}", true) } or {}) do
    table.insert(ranges, range(kw))
  end
  local header = self:stmt_unit(ctx, ranges)
  self:expr(node:field("value")[1], header)
  local own = not into and header or nil
  -- A switch jumps straight to the matching label, so a section depends on the switch and its own label only.
  local switch_controls = with(ctx.controls, own)
  local branches, has_else = {}, false
  for section in statements(body) do
    self:push()
    local label = span(section, keyword(section, ":", true))
    local h
    local controls = switch_controls
    if keyword(section, "default") then
      has_else = true
      if own then
        table.insert(own.ranges, label)
      end
    else
      h = into or self:unit({ label }, vim.list_slice(switch_controls))
      controls = with(switch_controls, not into and h or nil)
    end
    local prog = {}
    for child in statements(section) do
      if child:type():find("_statement$") or child:type() == "block" then
        table.insert(prog, self:statement(child, { into = into, controls = controls }))
      elseif h then
        -- case labels and patterns: `case int n when n > 0:` declares n and reads the guard.
        self:pattern(child, h)
      end
    end
    self:pop()
    table.insert(branches, { header = not into and h or nil, body = prog })
  end
  return { kind = "if", header = own, branches = branches, has_else = has_else }
end

--- try and its catches. A catch's header is `catch (E e) when (...)`: the exception variable it declares and the
--- filter it reads both decide whether the body runs. A catch that can leave makes the code after the try depend on
--- it (core's after_exit).
---@param node TSNode try_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:try(node, ctx)
  local into = ctx.into
  local item = { kind = "try", body = self:block(node:field("body")[1], ctx), branches = {} }
  for clause in statements(node) do
    if clause:type() == "catch_clause" then
      local clause_body = clause:field("body")[1]
      local decl = named_child(clause, "catch_declaration")
      local filter = named_child(clause, "catch_filter_clause")
      local h = self:stmt_unit(
        ctx,
        vim.list_extend({ span(clause, filter or decl or keyword(clause, "catch")) }, braces(clause_body))
      )
      self:push()
      local name = decl and decl:field("name")[1]
      if name then
        self:declare(name, h)
      end
      self:expr(filter, h)
      -- The catch decides whether its body runs, like an if.
      local prog = self:block(clause_body, { into = into, controls = with(ctx.controls, not into and h or nil) })
      self:pop()
      table.insert(item.branches, {
        header = not into and h or nil,
        body = prog,
        exits = core.may_leave(clause_body, EXITS, R.functions),
      })
    elseif clause:type() == "finally_clause" then
      item.finally = self:block(named_child(clause, "block"), ctx)
    end
  end
  return item
end

--- The parameters, as units of their own: methods, constructors, local functions and lambdas all carry them in
--- their own `parameters` field, so no declarator walk is needed as in C++. A setter's implicit `value` is added by
--- B:params as a parameter with nothing to fade.
---@param b utils.dataflow.CsBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.entry(b, fn)
  return b:params(fn)
end

--- The body's statements. An expression body (`int Area => w * h;`, `x => x + 1`) is one unit: there are no
--- statements to fade apart, and the parameters it reads stay bright with it.
---@param b utils.dataflow.CsBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.body(b, fn)
  local body = fn:field("body")[1]
  if body and body:type() ~= "block" then
    -- `=> expr`, or a lambda's expression body: one unit, returned.
    local expr = body:type() == "arrow_expression_clause" and body:named_child(0) or body
    local u = b:unit({ range(body) }, {})
    b:expr(expr, u)
    return { { kind = "unit", unit = u } }
  end
  return b:block(body, {})
end

return R
