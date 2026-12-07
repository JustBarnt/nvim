-- JavaScript and TypeScript rules for the data flow analysis (the javascript, typescript and tsx grammars share them).
-- Node names from nvim-treesitter's parsers, checked 2026-12-04.
--
-- Scopes: `let`, `const` and `class` are block-scoped; `var` and function declarations belong to the whole function
-- and are hoisted, so a name can be used above its `var`. Closures capture by reference, like Lua.
--
-- Calls: objects are passed by reference, so a call may change an object argument or the object a method is called
-- on. It can't change a primitive (number, string, boolean...), so an argument known to be one isn't counted as
-- written: from its TypeScript annotation (`n: number`) or its initial value (`let i = 0`). TypeScript's language
-- server marks no argument mutation (probed 2026-12-04), so this comes from the tree alone. Type annotations are
-- skipped as code.

local core = require("utils.dataflow.core")
local range, keyword, span, union, with, statements =
  core.range, core.keyword, core.span, core.union, core.with, core.statements

---@type utils.dataflow.Rules
local R = { methods = {} }
---@class utils.dataflow.JsBuilder : utils.dataflow.Builder
local B = R.methods

R.functions = {
  function_declaration = true,
  generator_function_declaration = true,
  function_expression = true,
  generator_function = true,
  ["function"] = true,
  arrow_function = true,
  method_definition = true,
  -- Top-level code (a module, a <script> in svelte or html) is analyzed like a function body.
  program = true,
}

local EXITS = {
  return_statement = true,
  break_statement = true,
  continue_statement = true,
  throw_statement = true,
}

-- Type positions: never code.
local TYPE_FIELDS = { type = true, return_type = true, type_arguments = true, type_parameters = true }

--- True for a TypeScript type node (an annotation, `Array<T>`, `string`, `Foo | Bar`): skipped when walking code, so
--- a type named like a variable isn't read as one. By node type, as fields (TYPE_FIELDS) don't reach every place a
--- type can sit; every type node's name ends in `_type` but a few, listed here.
---@param node TSNode
---@return boolean
local function is_type(node)
  local kind = node:type()
  return kind == "type_annotation"
    or kind == "type_arguments"
    or kind == "type_parameters"
    or kind == "predefined_type"
    or kind == "type_identifier"
    or kind:find("_type$") ~= nil
end

local PRIMITIVE_TYPES = {
  number = true,
  string = true,
  boolean = true,
  bigint = true,
  symbol = true,
  undefined = true,
  null = true,
}
local PRIMITIVE_VALUES = {
  number = true,
  string = true,
  template_string = true,
  ["true"] = true,
  ["false"] = true,
  null = true,
  undefined = true,
}

-- Methods and functions known not to change their arguments or object: queries and copies. Anything else counts as
-- maybe changing every object passed to it and the object it's called on (push, sort, splice, set, delete...).
local PURE = {}
for name in
  ([[
  at charAt charCodeAt concat endsWith entries every filter find findIndex findLast findLastIndex flat flatMap get has
  includes indexOf isArray isNaN join keys lastIndexOf localeCompare map match padEnd padStart parseFloat parseInt
  reduce reduceRight repeat replace replaceAll slice some split startsWith stringify parse substring toFixed
  toLowerCase toString toUpperCase trim trimEnd trimStart values
]]):gmatch("%S+")
do
  PURE[name] = true
end
-- Global objects whose methods only read their arguments.
local PURE_OBJECTS = { console = true, JSON = true, Math = true, Number = true, Object = true, String = true }

--- The variable node at the cursor: an identifier; a shorthand property (`x` in `{ x }` and `const { x } = o`), which
--- both names a key and reads or declares the variable; or the name in `this.name`, which the analysis treats as a
--- variable from outside the function, the way fields are in C++ and C#. Its variable is "this.name", so it never
--- meets a local called `name`.
---@param node TSNode
---@return TSNode?
function R.variable(node)
  local kind = node:type()
  if
    kind == "identifier"
    or kind == "shorthand_property_identifier"
    or kind == "shorthand_property_identifier_pattern"
  then
    return node
  end
  -- `this.name` is a variable too.
  local parent = node:parent()
  if
    (kind == "property_identifier" or kind == "private_property_identifier")
    and parent
    and parent:type() == "member_expression"
    and (parent:field("object")[1] or parent):type() == "this"
  then
    return node
  end
end

--- True when a value is a primitive whatever its operands: a literal, `!x`, `a + b`, `a < b`.
---@param node TSNode?
---@return boolean
local function primitive_value(node)
  if not node then
    return false
  end
  local kind = node:type()
  if PRIMITIVE_VALUES[kind] or kind == "unary_expression" then
    return true
  end
  if kind == "binary_expression" then
    local op = node:field("operator")[1]
    local text = op and op:type() or ""
    return text ~= "&&" and text ~= "||" and text ~= "??"
  end
  return false
end

--- True when a TypeScript annotation names a primitive type (`: number`, `: string | undefined`).
---@param annotation TSNode?
---@param source integer|string
---@return boolean
local function primitive_type(annotation, source)
  if not annotation then
    return false
  end
  local text = vim.treesitter.get_node_text(annotation, source):gsub("^:%s*", "")
  for part in text:gmatch("[^|]+") do
    if not PRIMITIVE_TYPES[vim.trim(part)] then
      return false
    end
  end
  return true
end

--- The variable node an expression is rooted in: `a` for `a`, `a.b`, `a?.b`, `a[i]`, `(a)`, `a!`; `x` for `this.x.y`.
---@param node TSNode?
---@return TSNode?
local function base(node)
  if not node then
    return nil
  end
  local kind = node:type()
  if kind == "identifier" or kind == "shorthand_property_identifier" then
    return node
  elseif kind == "member_expression" or kind == "subscript_expression" then
    local object = node:field("object")[1]
    if kind == "member_expression" and object and object:type() == "this" then
      return node:field("property")[1]
    end
    return base(object)
  elseif kind == "parenthesized_expression" or kind == "non_null_expression" or kind == "as_expression" then
    return base(node:named_child(0))
  end
end

--- `this.name`: a variable from outside the function, one per property.
---@param name TSNode property_identifier or private_property_identifier
---@param u utils.dataflow.Unit
---@param write boolean
function B:this_property(name, u, write)
  local var = self:outer_var("this." .. self:text(name))
  self:occur(name, var, u, write)
  u.reads[var] = true
  if write then
    u.writes[var] = true
  end
end

--- Reads in an expression, into `u`.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:expr(node, u)
  if not node or is_type(node) then
    return
  end
  local kind = node:type()
  if kind == "identifier" or kind == "shorthand_property_identifier" then
    self:read(node, u)
  elseif kind == "this" then
    u.reads[self:outer_var("this")] = true
  elseif kind == "assignment_expression" then
    self:expr(node:field("right")[1], u)
    self:target(node:field("left")[1], u)
  elseif kind == "augmented_assignment_expression" then
    -- `a += b`, `a ??= b`: the old value flows in.
    local left = node:field("left")[1]
    self:expr(node:field("right")[1], u)
    self:expr(left, u)
    self:target(left, u)
  elseif kind == "update_expression" then
    local arg = node:field("argument")[1]
    self:expr(arg, u)
    self:target(arg, u)
  elseif kind == "call_expression" or kind == "new_expression" then
    self:call(node, u)
  elseif kind == "member_expression" then
    local object = node:field("object")[1]
    if object and object:type() == "this" then
      self:this_property(node:field("property")[1], u, false)
    else
      -- `a.b`, `a?.b`: the property is a name.
      self:expr(object, u)
    end
  elseif kind == "pair" then
    -- `{ key: value }`: a computed key (`[k]: v`) is read, a plain one is a name.
    local key = node:field("key")[1]
    if key and key:type() == "computed_property_name" then
      self:expr(key, u)
    end
    self:expr(node:field("value")[1], u)
  elseif R.functions[kind] then
    self:closure(node, u)
  elseif kind == "jsx_attribute" then
    -- `<C value={a}>`: the attribute name is a name, its expression is read.
    for child in statements(node) do
      if child:type() ~= "property_identifier" then
        self:expr(child, u)
      end
    end
  elseif kind == "property_identifier" or kind == "private_property_identifier" then
    return
  else
    for child, field in node:iter_children() do
      if child:named() and not TYPE_FIELDS[field or ""] then
        self:expr(child, u)
      end
    end
  end
end

--- A call: everything in it is read. An object argument counts as maybe changed, a primitive one can't be; the
--- object a method is called on counts as maybe changed. Known queries change neither.
---@param node TSNode call_expression or new_expression
---@param u utils.dataflow.Unit
function B:call(node, u)
  u.has_call = true
  local fn = node:field("function")[1] or node:field("constructor")[1]
  local pure = false
  if fn and fn:type() == "member_expression" then
    local object, property = fn:field("object")[1], fn:field("property")[1]
    local object_name = object and object:type() == "identifier" and self:text(object) or ""
    pure = (property and PURE[self:text(property)]) or PURE_OBJECTS[object_name] or false
    if PURE_OBJECTS[object_name] then
      self:expr(property, u)
    else
      self:expr(fn, u)
      if not pure then
        self:touch_node(base(fn), u)
      end
    end
  else
    pure = fn and fn:type() == "identifier" and PURE[self:text(fn)] or false
    self:expr(fn, u)
  end
  for arg in statements(node:field("arguments")[1]) do
    self:expr(arg, u)
    local root = base(arg:type() == "spread_element" and arg:named_child(0) or arg)
    local var = root and self.var_of[root:id()]
    if var and not pure and not var.primitive then
      self:touch_node(root, u)
    end
  end
end

--- An assignment target: a variable, a property (`a.b`, `a[i]`, `this.x`), or a destructuring pattern.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:target(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" or kind == "shorthand_property_identifier_pattern" then
    self:assign(node, u)
  elseif kind == "member_expression" and (node:field("object")[1] or node):type() == "this" then
    self:this_property(node:field("property")[1], u, true)
  elseif kind == "object_pattern" or kind == "array_pattern" then
    for child in statements(node) do
      self:target(child, u)
    end
  elseif kind == "pair_pattern" then
    local key = node:field("key")[1]
    if key and key:type() == "computed_property_name" then
      self:expr(key, u)
    end
    self:target(node:field("value")[1], u)
  elseif kind == "rest_pattern" then
    self:target(node:named_child(0), u)
  elseif kind == "assignment_pattern" or kind == "object_assignment_pattern" then
    -- `[a = 1] = xs`: the default is read.
    self:expr(node:field("right")[1], u)
    self:target(node:field("left")[1], u)
  elseif kind == "parenthesized_expression" or kind == "non_null_expression" then
    self:target(node:named_child(0), u)
  else
    self:expr(node, u)
    self:touch_node(base(node), u, true)
  end
end

--- Declares every name a pattern binds: `a`, `{ a, b: c }`, `[a, ...rest]`, `a = 1`. `primitive` marks names known
--- to hold a primitive.
---@param node TSNode?
---@param u utils.dataflow.Unit
---@param primitive? boolean
---@param var_scope? boolean declare in the function's scope (`var`) instead of the block's
function B:pattern(node, u, primitive, var_scope)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" or kind == "shorthand_property_identifier_pattern" then
    local var
    if var_scope then
      -- Hoisted: the same variable everywhere in the function, declared up front by `hoist`.
      var = self:assign(node, u)
    else
      var = self:declare(node, u)
    end
    var.primitive = primitive or nil
  elseif kind == "object_pattern" or kind == "array_pattern" then
    for child in statements(node) do
      self:pattern(child, u, false, var_scope)
    end
  elseif kind == "pair_pattern" then
    local key = node:field("key")[1]
    if key and key:type() == "computed_property_name" then
      self:expr(key, u)
    end
    self:pattern(node:field("value")[1], u, false, var_scope)
  elseif kind == "rest_pattern" then
    self:pattern(node:named_child(0), u, false, var_scope)
  elseif kind == "assignment_pattern" or kind == "object_assignment_pattern" then
    local default = node:field("right")[1]
    self:expr(default, u)
    self:pattern(node:field("left")[1], u, primitive or primitive_value(default), var_scope)
  end
end

--- `var` names and function declarations belong to the whole function and can be used above where they appear: declare
--- them up front, in the function's scope. Nested functions and classes keep their own.
---@param node TSNode?
---@param scope table<string, utils.dataflow.Var> the function's scope
function B:hoist(node, scope)
  for child in statements(node) do
    local kind = child:type()
    if kind == "variable_declaration" then
      for decl in statements(child) do
        self:hoist_pattern(decl:field("name")[1], scope)
      end
    elseif kind == "function_declaration" or kind == "generator_function_declaration" then
      self:hoist_pattern(child:field("name")[1], scope)
    elseif kind == "for_in_statement" and (child:field("kind")[1] or child):type() == "var" then
      self:hoist_pattern(child:field("left")[1], scope)
    end
    if not R.functions[kind] and kind ~= "class_declaration" and kind ~= "class" then
      self:hoist(child, scope)
    end
  end
end

--- The names a hoisted declaration makes, through any destructuring (`var { a, b: [c] } = o`, a function's name,
--- `for (var k in o)`), created in the function's scope before the body is walked (B:hoist), so a use above the
--- declaration finds the same variable. Only the variables are made here; the declaration still writes them where it
--- stands.
---@param node TSNode?
---@param scope table<string, utils.dataflow.Var>
function B:hoist_pattern(node, scope)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" or kind == "shorthand_property_identifier_pattern" then
    local name = self:text(node)
    scope[name] = scope[name] or { name = name }
  elseif kind == "pair_pattern" then
    self:hoist_pattern(node:field("value")[1], scope)
  elseif kind == "assignment_pattern" or kind == "object_assignment_pattern" then
    self:hoist_pattern(node:field("left")[1], scope)
  elseif kind == "object_pattern" or kind == "array_pattern" or kind == "rest_pattern" then
    for child in statements(node) do
      self:hoist_pattern(child, scope)
    end
  end
end

--- A closure inside the function being analyzed: it captures by reference, so its reads and writes of outer variables
--- count where it is written, in `u`, and its writes only maybe happen.
---@param node TSNode
---@param u utils.dataflow.Unit
function B:closure(node, u)
  local before = union(u.writes)
  local outer = #self.scopes
  self:push()
  self:params(node, u)
  local body = node:field("body")[1]
  if body and body:type() == "statement_block" then
    self:hoist(body, self.scopes[#self.scopes])
    self:block(body, { into = u })
  else
    self:expr(body, u)
  end
  self:pop()
  self:closure_done(u, before, self:closure_locals(u, outer))
end

--- Declares a function's parameters. With `u` they go into it (a closure inside); without, each gets its own unit,
--- returned (the function being focused).
---@param fn TSNode
---@param u? utils.dataflow.Unit
---@return utils.dataflow.Prog
function B:params(fn, u)
  local entry = {}
  local params = fn:field("parameters")[1] or fn:field("parameter")[1]
  local list = params and params:type() == "formal_parameters" and params or nil
  local function param(node, pattern, value, primitive)
    local pu = u or self:unit({ range(node) }, {})
    self:expr(value, pu)
    self:pattern(pattern, pu, primitive)
    if not u then
      table.insert(entry, { kind = "unit", unit = pu })
    end
  end
  if params and not list then
    -- `x => ...`: a single bare parameter.
    param(params, params, nil, false)
  end
  for p in statements(list) do
    local kind = p:type()
    if kind == "required_parameter" or kind == "optional_parameter" then
      local value = p:field("value")[1]
      param(p, p:field("pattern")[1], value, primitive_type(p:field("type")[1], self.source) or primitive_value(value))
    else
      -- JavaScript: `a`, `a = 1`, `...a`, `{ a }`; `pattern` reads a default itself.
      param(p, p, nil, false)
    end
  end
  return entry
end

--- The `{` and `}` of a statement block, so they fade with their header.
---@param body TSNode?
---@return utils.dataflow.Range[]
local function braces(body)
  local out = {}
  if body and body:type() == "statement_block" then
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
  local is_block = node:type() == "statement_block" or node:type() == "program"
  if is_block then
    self:push()
  end
  local iter = is_block and statements(node)
    or (function()
      local done = false
      return function()
        if not done then
          done = true
          return node
        end
      end
    end)()
  for child in iter do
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

--- True when a branch of the if can leave the enclosing block: return, break, continue, throw.
---@param node TSNode if_statement
---@return boolean
function B:exits(node)
  local branches = { node:field("consequence")[1] }
  local alt = node:field("alternative")[1]
  if alt then
    table.insert(branches, alt:named_child(alt:named_child_count() - 1))
  end
  for _, branch in ipairs(branches) do
    if EXITS[branch:type()] then
      return true
    end
    for stmt in statements(branch:type() == "statement_block" and branch or nil) do
      if EXITS[stmt:type()] then
        return true
      end
    end
  end
  return false
end

--- `let a = 1, { b } = o;` (block-scoped) or `var c = 2;` (the function's).
---@param node TSNode lexical_declaration or variable_declaration
---@param u utils.dataflow.Unit
function B:declaration(node, u)
  local var_scope = node:type() == "variable_declaration"
  for decl in statements(node) do
    local name, value = decl:field("name")[1], decl:field("value")[1]
    if name and not value then
      -- `let x;`, `var x;`: the cursor on it means the whole variable (see analyze_tree).
      self.whole_var[name:id()] = true
    end
    if name and var_scope and not value then
      -- `var x;` names a hoisted variable without changing it: it keeps the value it had.
      self:occur(name, self:lookup(self:text(name)), u, false)
    elseif name then
      self:expr(value, u)
      local primitive = primitive_type(decl:field("type")[1], self.source) or primitive_value(value)
      self:pattern(name, u, primitive, var_scope)
    end
  end
end

--- One statement: blocks, ifs, loops, for-in/of, switches and trys get their own shape; `export` is looked through to
--- what it exports; anything else is one unit. A label is looked through too, and unlike C++ and C# it keeps program
--- order: JavaScript has no goto, and a label is only a target for break and continue, which jump out of the
--- labelled statement, never into code elsewhere.
---@param node TSNode
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:statement(node, ctx)
  local kind = node:type()
  if kind == "statement_block" then
    return { kind = "block", body = self:block(node, ctx) }
  elseif kind == "if_statement" then
    return self:if_statement(node, ctx)
  elseif kind == "while_statement" or kind == "do_statement" then
    return self:loop(node, ctx)
  elseif kind == "for_statement" then
    return self:for_loop(node, ctx)
  elseif kind == "for_in_statement" then
    return self:for_in(node, ctx)
  elseif kind == "switch_statement" then
    return self:switch(node, ctx)
  elseif kind == "try_statement" then
    return self:try(node, ctx)
  elseif kind == "export_statement" and node:field("declaration")[1] then
    return self:statement(node:field("declaration")[1], ctx)
  elseif kind == "labeled_statement" then
    local inner = node:field("body")[1]
    if inner then
      return self:statement(inner, ctx)
    end
  end

  local u = self:stmt_unit(ctx, { range(node) })
  if kind == "lexical_declaration" or kind == "variable_declaration" then
    self:declaration(node, u)
  elseif kind == "function_declaration" or kind == "generator_function_declaration" then
    -- Hoisted: the name already exists in the function's scope; this declaration writes it.
    local name = node:field("name")[1]
    if name then
      self:assign(name, u)
    end
    self:closure(node, u)
  elseif kind == "class_declaration" then
    local name = node:field("name")[1]
    if name then
      self:declare(name, u)
    end
  elseif
    kind ~= "interface_declaration"
    and kind ~= "type_alias_declaration"
    and kind ~= "import_statement"
    and kind ~= "empty_statement"
  then
    -- expression statements, return, throw, and anything unknown: everything in it is read and assigned.
    self:expr(node, u)
  end
  return { kind = "unit", unit = u }
end

--- An if: its header is `if (...)` with the braces and `else`, fading together. No scope for the condition, which
--- can't declare anything in JavaScript.
---@param node TSNode if_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:if_statement(node, ctx)
  local into = ctx.into
  local consequence = node:field("consequence")[1]
  local alt = node:field("alternative")[1]
  local alternative = alt and alt:named_child(alt:named_child_count() - 1)
  local ranges = vim.list_extend({ span(node, node:field("condition")[1]) }, braces(consequence))
  if alt then
    local else_kw = keyword(alt, "else")
    if else_kw then
      table.insert(ranges, range(else_kw))
    end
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

--- while and do-while, as in C++: a do-while's header is `do` and `while (...)` at the two ends of the body, and it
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
    ranges = { span(node, node:field("condition")[1]) }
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

--- `for (init; cond; increment)`: init runs once before the loop, the condition is the header, the increment runs after
--- the body each time. Their punctuation stays bright.
---@param node TSNode for_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:for_loop(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local items = {}
  self:push()
  local init = node:field("initializer")[1]
  if init then
    local u = self:stmt_unit(ctx, { range(init) })
    if init:type() == "lexical_declaration" or init:type() == "variable_declaration" then
      self:declaration(init, u)
    else
      self:expr(init, u)
    end
    table.insert(items, { kind = "unit", unit = u })
  end
  local cond = node:field("condition")[1]
  local ranges = { range(keyword(node, "for") or node) }
  if cond then
    table.insert(ranges, range(cond))
  end
  vim.list_extend(ranges, braces(body))
  local header = self:stmt_unit(ctx, ranges)
  self:expr(cond, header)
  local controls = with(ctx.controls, not into and header or nil)
  local prog = self:block(body, { into = into, controls = controls })
  local increment = node:field("increment")[1]
  if increment then
    local u = into or self:unit({ range(increment) }, vim.list_slice(controls))
    self:expr(increment, u)
    table.insert(prog, { kind = "unit", unit = u })
  end
  self:pop()
  table.insert(items, { kind = "loop", header = not into and header or nil, body = prog })
  return { kind = "block", body = items }
end

--- `for (const x of xs)`, `for (k in obj)`: reads the collection, writes the loop variable (declared when it has a
--- `let`, `const` or `var`).
---@param node TSNode for_in_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:for_in(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local header = self:stmt_unit(ctx, vim.list_extend({ span(node, keyword(node, ")")) }, braces(body)))
  self:push()
  self:expr(node:field("right")[1], header)
  local kind = node:field("kind")[1]
  local left = node:field("left")[1]
  if kind then
    self:pattern(left, header, false, kind:type() == "var")
  else
    self:target(left, header)
  end
  local prog = self:block(body, { into = into, controls = with(ctx.controls, not into and header or nil) })
  self:pop()
  return { kind = "loop", header = not into and header or nil, body = prog }
end

--- `switch`: one branch per case. A switch jumps straight to the matching label, so a case's statements depend on the
--- switch and their own label, not on the labels above them.
---@param node TSNode switch_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:switch(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local value = node:field("value")[1]
  local ranges = { span(node, value) }
  for _, kw in ipairs(body and { keyword(body, "{"), keyword(body, "}", true) } or {}) do
    table.insert(ranges, range(kw))
  end
  local header = self:stmt_unit(ctx, ranges)
  self:expr(value, header)
  local own = not into and header or nil
  local switch_controls = with(ctx.controls, own)
  local branches, has_else = {}, false
  self:push()
  for case in statements(body) do
    local label = span(case, keyword(case, ":"))
    local h
    local controls = switch_controls
    local case_value = case:field("value")[1]
    if case:type() == "switch_default" then
      has_else = true
      if own then
        table.insert(own.ranges, label)
      end
    else
      h = into or self:unit({ label }, vim.list_slice(switch_controls))
      self:expr(case_value, h)
      controls = with(switch_controls, not into and h or nil)
    end
    local prog = {}
    for _, stmt in ipairs(case:field("body")) do
      table.insert(prog, self:statement(stmt, { into = into, controls = controls }))
    end
    table.insert(branches, { header = not into and h or nil, body = prog })
  end
  self:pop()
  return { kind = "if", header = own, branches = branches, has_else = has_else }
end

--- try, its one catch and its finally. The catch's header declares its parameter, which can be a destructuring
--- pattern (`catch ({ message })`) or left out (`catch {`); a catch that can leave makes the code after the try depend
--- on it (core's after_exit). The finally runs after either path.
---@param node TSNode try_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:try(node, ctx)
  local into = ctx.into
  local item = { kind = "try", body = self:block(node:field("body")[1], ctx), branches = {} }
  local handler = node:field("handler")[1]
  if handler then
    local body = handler:field("body")[1]
    local param = handler:field("parameter")[1]
    local header_end = keyword(handler, ")") or param or keyword(handler, "catch")
    local h = self:stmt_unit(ctx, vim.list_extend({ span(handler, header_end) }, braces(body)))
    self:push()
    self:pattern(param, h)
    -- The catch decides whether its body runs, like an if.
    local prog = self:block(body, { into = into, controls = with(ctx.controls, not into and h or nil) })
    self:pop()
    table.insert(
      item.branches,
      { header = not into and h or nil, body = prog, exits = core.may_leave(body, EXITS, R.functions) }
    )
  end
  local finalizer = node:field("finalizer")[1]
  if finalizer then
    item.finally = self:block(finalizer:field("body")[1], ctx)
  end
  return item
end

--- The parameters, then the hoisted names: every `var` and function declaration in the body is made in the
--- function's scope before any statement is walked, as JavaScript does, so a use above its `var` or a call to a
--- function declared further down finds the right variable. A whole script (`program`) is analyzed as a function.
---@param b utils.dataflow.JsBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.entry(b, fn)
  local entry = b:params(fn)
  b:hoist(fn:type() == "program" and fn or fn:field("body")[1], b.scopes[#b.scopes])
  return entry
end

--- The body's statements; an arrow function with an expression body (`x => x * 2`) is one unit, with nothing to fade
--- apart.
---@param b utils.dataflow.JsBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.body(b, fn)
  local body = fn:type() == "program" and fn or fn:field("body")[1]
  if body and body:type() ~= "statement_block" and body:type() ~= "program" then
    -- `x => expr`: one unit, returned.
    local u = b:unit({ range(body) }, {})
    b:expr(body, u)
    return { { kind = "unit", unit = u } }
  end
  return b:block(body, {})
end

return R
