-- PHP rules for the data flow analysis. Node names from nvim-treesitter's PHP parser, checked 2026-12-04.
-- PHP keeps every variable for the whole function (no block scopes), so a name means one variable throughout. Closures
-- say what they capture: `use ($a)` copies, `use (&$a)` may write back; arrow functions read what they mention.
-- A property or element write (`$o->p = $v`, `$a[] = $v`) changes part of its base variable.

local core = require("utils.dataflow.core")
local range, keyword, named_child, span, with, statements =
  core.range, core.keyword, core.named_child, core.span, core.with, core.statements

---@type utils.dataflow.Rules
local R = { methods = {} }
---@class utils.dataflow.PhpBuilder : utils.dataflow.Builder
---@field globals table<string, true> names bound to globals by `global $x`
local B = R.methods

R.functions = {
  function_definition = true,
  method_declaration = true,
  anonymous_function = true,
  arrow_function = true,
}

local CALLS = {
  function_call_expression = true,
  member_call_expression = true,
  nullsafe_member_call_expression = true,
  scoped_call_expression = true,
  object_creation_expression = true,
}
local EXITS = { return_statement = true, break_statement = true, continue_statement = true, goto_statement = true }
-- For a catch body, searched at any depth: `throw` is an expression in PHP 8, so it's matched by itself.
local CATCH_EXITS = vim.tbl_extend("force", EXITS, { throw_expression = true })
local SUPERGLOBALS = {
  ["$this"] = true,
  ["$GLOBALS"] = true,
  ["$_SERVER"] = true,
  ["$_GET"] = true,
  ["$_POST"] = true,
  ["$_FILES"] = true,
  ["$_COOKIE"] = true,
  ["$_SESSION"] = true,
  ["$_REQUEST"] = true,
  ["$_ENV"] = true,
}

-- Built-in functions known not to change their arguments: PHP passes arrays and scalars by value, so only functions
-- taking a reference (sort, array_push, preg_match's matches...) can. Any other call counts as maybe changing every
-- variable passed to it, since an object argument can be changed through its methods.
local PURE = {}
for name in
  ([[
  abs array_filter array_key_exists array_key_first array_key_last array_keys array_map array_merge array_reverse
  array_search array_slice array_sum array_unique array_values boolval ceil count date empty explode floatval floor
  get_class gettype implode in_array intval is_array is_bool is_callable is_float is_int is_null is_numeric is_object
  is_string isset json_decode json_encode join max microtime min number_format print_r range round sizeof sprintf
  str_contains str_ends_with str_repeat str_replace str_starts_with strlen strpos strtolower strtoupper strval substr
  time trim ucfirst var_dump var_export
]]):gmatch("%S+")
do
  PURE[name] = true
end

--- The variable node at the cursor: `$x` is a variable_name holding a `name` (`x`), and the cursor usually lands on
--- the inner name, so it steps up to the variable_name. A static property (`self::$count`) is left out: it is the
--- class's, not a variable of the function.
---@param node TSNode
---@return TSNode?
function R.variable(node)
  if node:type() == "name" then
    node = node:parent()
  end
  if not node or node:type() ~= "variable_name" then
    return nil
  end
  -- `self::$count` is a static property, not a variable of the function.
  local parent = node:parent()
  if parent and parent:type() == "scoped_property_access_expression" then
    return nil
  end
  return node
end

--- One scope for the whole function. Names are local unless they're $this, a superglobal, or bound by `global`.
---@param name string
---@return utils.dataflow.Var
function B:lookup(name)
  if SUPERGLOBALS[name] or (self.globals and self.globals[name]) then
    return self:outer_var(name)
  end
  local scope = self.scopes[1]
  scope[name] = scope[name] or { name = name }
  return scope[name]
end

--- The variable an expression is rooted in: `$a` for `$a`, `$a[1]`, `$a->b`, `$a->m()`; nil for anything else.
---@param node TSNode?
---@return TSNode?
local function base(node)
  if not node then
    return nil
  end
  local kind = node:type()
  if kind == "variable_name" then
    return R.variable(node)
  elseif kind == "subscript_expression" or kind == "parenthesized_expression" or kind == "by_ref" then
    return base(node:named_child(0))
  elseif kind == "argument" then
    -- A named argument (`name: $x`) has its name first: the value is the last child.
    return base(node:named_child(node:named_child_count() - 1))
  elseif kind:find("member_access_expression", 1, true) or kind:find("member_call_expression", 1, true) then
    return base(node:field("object")[1])
  end
end

--- The function a call names, lowercase without a namespace, for the PURE list; nil when it isn't a plain name.
---@param self utils.dataflow.PhpBuilder
---@param callee TSNode?
---@return string?
local function call_name(self, callee)
  if callee and (callee:type() == "name" or callee:type() == "qualified_name") then
    return (self:text(callee):match("([%w_]+)$") or ""):lower()
  end
end

--- Reads in an expression, into `u`. Calls count as maybe changing their arguments and receiver.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:expr(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "variable_name" then
    if R.variable(node) then
      self:read(node, u)
    end
  elseif kind == "assignment_expression" or kind == "reference_assignment_expression" then
    local right = node:field("right")[1]
    self:expr(right, u)
    self:target(node:field("left")[1], u)
    if kind == "reference_assignment_expression" then
      -- `$a = &$b`: both names now share one value, so a write to either reaches both.
      self:touch_node(base(right), u)
    end
  elseif kind == "augmented_assignment_expression" or kind == "update_expression" then
    -- `$a += 1`, `$i++`: the new value comes from the old one.
    if kind == "augmented_assignment_expression" then
      self:expr(node:field("right")[1], u)
    end
    local target = node:field(kind == "update_expression" and "argument" or "left")[1]
    if target and target:type() == "variable_name" then
      local var = self:assign(target, u)
      u.reads[var] = true
    else
      self:expr(target, u)
      self:touch_node(base(target), u, true)
    end
  elseif CALLS[kind] then
    self:call(node, u)
  elseif kind == "member_access_expression" or kind == "nullsafe_member_access_expression" then
    self:expr(node:field("object")[1], u)
    -- `$o->$name` reads $name; `$o->name` is a property name.
    local name = node:field("name")[1]
    if name and name:type() == "variable_name" then
      self:expr(name, u)
    end
  elseif kind == "scoped_property_access_expression" then
    local scope = node:field("scope")[1]
    if scope and scope:type() ~= "name" and scope:type() ~= "relative_scope" then
      self:expr(scope, u)
    end
  elseif kind == "anonymous_function" then
    -- Only what `use` lists reaches it: copies are read now, references may be written later.
    for item in statements(named_child(node, "anonymous_function_use_clause")) do
      if item:type() == "by_ref" then
        local var_node = named_child(item, "variable_name")
        if var_node then
          local var = self:read(var_node, u)
          u.writes[var] = true
          self.closure_writes[var] = true
        end
      else
        self:expr(item, u)
      end
    end
  elseif kind == "arrow_function" then
    -- `fn($x) => $x + $a` copies every outer variable it mentions, when it is created.
    local params = {}
    for p in statements(node:field("parameters")[1]) do
      local name = p:field("name")[1]
      if name then
        params[self:text(name)] = true
      end
    end
    self:captures(node:field("body")[1], params, u)
  else
    for child in statements(node) do
      self:expr(child, u)
    end
  end
end

--- The outer variables an arrow function's body mentions, read into `u`.
---@param node TSNode?
---@param params table<string, true>
---@param u utils.dataflow.Unit
function B:captures(node, params, u)
  if not node then
    return
  end
  if node:type() == "variable_name" then
    if R.variable(node) and not params[self:text(node)] then
      self:read(node, u)
    end
    return
  end
  for child in statements(node) do
    self:captures(child, params, u)
  end
end

--- A call: everything in it is read; unless it's a known pure built-in, each argument's variable and the receiver may
--- change.
---@param node TSNode
---@param u utils.dataflow.Unit
function B:call(node, u)
  u.has_call = true
  local kind = node:type()
  local callee = node:field("function")[1] or node:field("name")[1]
  for child in statements(node) do
    -- Names (functions, methods, classes) aren't variables; everything else is read.
    if child:type() ~= "name" and child:type() ~= "qualified_name" and child:type() ~= "relative_scope" then
      self:expr(child, u)
    end
  end
  local pure = kind == "function_call_expression" and PURE[call_name(self, callee) or ""]
  if not pure then
    for arg in statements(node:field("arguments")[1] or named_child(node, "arguments")) do
      self:touch_node(base(arg), u)
    end
  end
  if kind:find("member_call_expression", 1, true) then
    self:touch_node(base(node:field("object")[1]), u)
  end
end

--- An assignment target: a whole-value write to a variable, a partial one through an element or property, or a
--- destructuring `[$a, $b] = ...`.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:target(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "variable_name" then
    self:assign(node, u)
  elseif kind == "list_literal" or kind == "array_creation_expression" or kind == "array_element_initializer" then
    -- `[$k => $v] = ...`: keys are read, values written; the last named child is the value.
    local last = node:named_child(node:named_child_count() - 1)
    for child in statements(node) do
      if kind == "array_element_initializer" and child ~= last then
        self:expr(child, u)
      else
        self:target(child, u)
      end
    end
  elseif kind == "by_ref" then
    self:target(node:named_child(0), u)
  elseif kind == "pair" then
    -- foreach ($items as $k => $v): both are written.
    for child in statements(node) do
      self:target(child, u)
    end
  else
    self:expr(node, u)
    self:touch_node(base(node), u, true)
  end
end

--- The `{` and `}` of a compound body, so they fade with their header.
---@param body TSNode?
---@return utils.dataflow.Range[]
local function braces(body)
  local out = {}
  if body and body:type() == "compound_statement" then
    for _, kw in ipairs { keyword(body, "{"), keyword(body, "}", true) } do
      table.insert(out, range(kw))
    end
  end
  return out
end

--- The statements of a branch body, whatever its form: a `{ }` block, the colon syntax (`if (...): ... endif;`, a
--- colon_block), or one statement with no braces at all, which PHP allows like C. Lets `exits` look at every form the
--- same way.
---@param body TSNode?
---@return fun(): TSNode?
local function body_statements(body)
  if body and (body:type() == "compound_statement" or body:type() == "colon_block") then
    return statements(body)
  end
  local done = false
  return function()
    if not done and body then
      done = true
      return body
    end
  end
end

--- True when an if statement has a branch that can leave the enclosing block: return, break, continue, goto, throw.
---@param node TSNode if_statement
---@return boolean
local function exits(node)
  local bodies = { node:field("body")[1] }
  for _, alt in ipairs(node:field("alternative")) do
    table.insert(bodies, alt:field("body")[1])
  end
  for _, body in ipairs(bodies) do
    for stmt in body_statements(body) do
      local inner = stmt:type() == "expression_statement" and stmt:named_child(0)
      if EXITS[stmt:type()] or (inner and inner:type() == "throw_expression") then
        return true
      end
    end
  end
  return false
end

--- The statements of a body: a `{ }` block, a `: ... endif;` block, or a single statement.
---@param node TSNode?
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Prog
function B:block(node, ctx)
  local prog = {}
  for child in body_statements(node) do
    local item = self:statement(child, ctx)
    table.insert(prog, item)
    if (child:type() == "if_statement" and exits(child)) or child:type() == "try_statement" then
      ctx = self:after_exit(ctx, item)
    end
  end
  return prog
end

--- One statement: blocks, ifs, switches, loops (foreach among them) and trys get their own shape; anything else is
--- one unit. `unset($x)` is a write: it ends the variable's value, so later reads don't come from the writes before.
---@param node TSNode
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:statement(node, ctx)
  local kind = node:type()
  if kind == "compound_statement" then
    return { kind = "block", body = self:block(node, ctx) }
  elseif kind == "if_statement" then
    return self:if_statement(node, ctx)
  elseif kind == "switch_statement" then
    return self:switch(node, ctx)
  elseif kind == "while_statement" or kind == "do_statement" or kind == "foreach_statement" then
    return self:loop(node, ctx)
  elseif kind == "for_statement" then
    return self:for_loop(node, ctx)
  elseif kind == "try_statement" then
    return self:try(node, ctx)
  end

  local u = self:stmt_unit(ctx, { range(node) })
  if kind == "unset_statement" then
    for v in statements(node) do
      if v:type() == "variable_name" then
        self:assign(v, u)
      else
        self:target(v, u)
      end
    end
  elseif kind == "global_declaration" then
    self.globals = self.globals or {}
    for v in statements(node) do
      self.globals[self:text(v)] = true
      self:read(v, u)
    end
  elseif kind == "function_static_declaration" then
    -- `static $n = 0`: the value persists between calls, so the old value still flows in.
    for decl in statements(node) do
      self:expr(decl:field("value")[1], u)
      local name = decl:field("name")[1]
      if name then
        core.touch(self:assign(name, u), u)
      end
    end
  elseif kind == "goto_statement" or kind == "named_label_statement" then
    self.has_goto = true
  elseif kind ~= "function_definition" and kind ~= "class_declaration" then
    -- expression statements, return, echo, and anything unknown: everything in it is read (and assigned, if it is).
    self:expr(node, u)
  end
  return { kind = "unit", unit = u }
end

--- An if with its elseif chain. Each elseif has its own header, and a later branch depends on every earlier
--- condition, as in Lua. No scope opens anywhere: PHP keeps a variable for the whole function, so one assigned in a
--- branch is the same variable after the if.
---@param node TSNode if_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:if_statement(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local cond = node:field("condition")[1]
  local header = self:stmt_unit(ctx, vim.list_extend({ span(node, cond) }, braces(body)))
  self:expr(cond, header)
  local own = not into and header or nil
  local controls = with(ctx.controls, own)
  local branches = { { body = self:block(body, { into = into, controls = controls }) } }
  local has_else = false
  for _, alt in ipairs(node:field("alternative")) do
    local alt_body = alt:field("body")[1]
    if alt:type() == "else_if_clause" then
      local alt_cond = alt:field("condition")[1]
      local h = into or self:unit(vim.list_extend({ span(alt, alt_cond) }, braces(alt_body)), vim.list_slice(controls))
      self:expr(alt_cond, h)
      -- Later branches run only when this condition is false, so they depend on it too.
      controls = with(controls, not into and h or nil)
      local prog = self:block(alt_body, { into = into, controls = controls })
      table.insert(branches, { header = not into and h or nil, body = prog })
    else
      has_else = true
      if own then
        local else_kw = keyword(alt, "else")
        vim.list_extend(own.ranges, vim.list_extend(else_kw and { range(else_kw) } or {}, braces(alt_body)))
      end
      table.insert(branches, { body = self:block(alt_body, { into = into, controls = controls }) })
    end
  end
  return { kind = "if", header = own, branches = branches, has_else = has_else }
end

--- `switch`: one branch per case.
---@param node TSNode switch_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:switch(node, ctx)
  local into = ctx.into
  local block = node:field("body")[1]
  local cond = node:field("condition")[1]
  local ranges = { span(node, cond) }
  for _, kw in ipairs(block and { keyword(block, "{"), keyword(block, "}", true) } or {}) do
    table.insert(ranges, range(kw))
  end
  local header = self:stmt_unit(ctx, ranges)
  self:expr(cond, header)
  local own = not into and header or nil
  -- A switch jumps straight to the matching label, so a case depends on the switch and its own label only.
  local switch_controls = with(ctx.controls, own)
  local branches, has_else = {}, false
  for case in statements(block) do
    local value = case:field("value")[1]
    local h
    local controls = switch_controls
    if case:type() == "case_statement" then
      h = into or self:unit({ span(case, keyword(case, ":")) }, vim.list_slice(switch_controls))
      self:expr(value, h)
      controls = with(switch_controls, not into and h or nil)
    else
      has_else = true
      if own then
        table.insert(own.ranges, span(case, keyword(case, ":")))
      end
    end
    local prog = {}
    for stmt in statements(case) do
      if stmt ~= value then
        table.insert(prog, self:statement(stmt, { into = into, controls = controls }))
      end
    end
    table.insert(branches, { header = not into and h or nil, body = prog })
  end
  return { kind = "if", header = own, branches = branches, has_else = has_else }
end

--- while, do-while and foreach. foreach's header reads the collection and writes the key and value each time round;
--- `&$v` makes the value an alias of the elements, so writing it changes the collection. A do-while is a "repeat",
--- whose body runs before the condition is read.
---@param node TSNode while_statement, do_statement or foreach_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:loop(node, ctx)
  local kind = node:type()
  local into = ctx.into
  local body = node:field("body")[1] or named_child(node, "compound_statement")
  local ranges
  if kind == "do_statement" then
    local do_kw, while_kw = keyword(node, "do"), keyword(node, "while")
    ranges = { range(do_kw or node) }
    if while_kw then
      local sr, sc = while_kw:range()
      local _, _, er, ec = node:range()
      table.insert(ranges, { sr, sc, er, ec })
    end
  elseif kind == "foreach_statement" then
    ranges = { span(node, keyword(node, ")")) }
  else
    ranges = { span(node, node:field("condition")[1]) }
  end
  vim.list_extend(ranges, braces(body))
  local header = self:stmt_unit(ctx, ranges)
  local controls = with(ctx.controls, not into and header or nil)

  if kind == "foreach_statement" then
    -- foreach ($items as $k => $v): reads the collection, writes the key and value. `&$v` aliases the elements, so
    -- writes through it change the collection.
    local collection = node:named_child(0)
    self:expr(collection, header)
    for child in statements(node) do
      if child ~= collection and child ~= body then
        local alias = child:type() == "by_ref" or (child:type() == "pair" and named_child(child, "by_ref"))
        self:target(child, header)
        if alias then
          self:touch_node(base(collection), header)
        end
      end
    end
  else
    self:expr(node:field("condition")[1], header)
  end
  local prog = self:block(body, { into = into, controls = controls })
  return { kind = kind == "do_statement" and "repeat" or "loop", header = not into and header or nil, body = prog }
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
  for _, init in ipairs(node:field("initialize")) do
    local u = self:stmt_unit(ctx, { range(init) })
    self:expr(init, u)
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
  table.insert(items, { kind = "loop", header = not into and header or nil, body = prog })
  return { kind = "block", body = items }
end

--- try, its catches and finally. A catch's variable is assigned, not declared: there are no block scopes, so it is
--- the function's variable of that name, visible after the try. Whether a catch can leave uses CATCH_EXITS, which adds
--- `throw`: an expression in PHP 8, found at any depth in the catch's body.
---@param node TSNode try_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:try(node, ctx)
  local into = ctx.into
  local item = { kind = "try", body = self:block(node:field("body")[1], ctx), branches = {} }
  for clause in statements(node) do
    local clause_body = clause:field("body")[1]
    if clause:type() == "catch_clause" then
      local h = self:stmt_unit(ctx, vim.list_extend({ span(clause, keyword(clause, ")")) }, braces(clause_body)))
      local name = clause:field("name")[1]
      if name then
        self:assign(name, h)
      end
      -- The catch decides whether its body runs, like an if.
      local prog = self:block(clause_body, { into = into, controls = with(ctx.controls, not into and h or nil) })
      table.insert(item.branches, {
        header = not into and h or nil,
        body = prog,
        exits = core.may_leave(clause_body, CATCH_EXITS, R.functions),
      })
    elseif clause:type() == "finally_clause" then
      item.finally = self:block(clause_body, ctx)
    end
  end
  return item
end

--- Parameters, and what an anonymous function's `use` brings in: written once, at the start.
---@param b utils.dataflow.PhpBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.entry(b, fn)
  local entry = {}
  for p in statements(fn:field("parameters")[1]) do
    local name = p:field("name")[1]
    if name then
      local u = b:unit({ range(p) }, {})
      b:declare(name, u)
      table.insert(entry, { kind = "unit", unit = u })
    end
  end
  for item in statements(named_child(fn, "anonymous_function_use_clause")) do
    local name = item:type() == "by_ref" and named_child(item, "variable_name") or item
    local u = b:unit({ range(item) }, {})
    b:declare(name, u)
    table.insert(entry, { kind = "unit", unit = u })
  end
  return entry
end

--- The body's statements; an arrow function (`fn($x) => $x * 2`) is one expression, so one unit.
---@param b utils.dataflow.PhpBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.body(b, fn)
  local body = fn:field("body")[1]
  if fn:type() == "arrow_function" and body then
    -- `fn($x) => expr`: the body is one expression, returned.
    local u = b:unit({ range(body) }, {})
    b:expr(body, u)
    return { { kind = "unit", unit = u } }
  end
  return b:block(body, {})
end

return R
