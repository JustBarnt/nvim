-- C++ rules for the data flow analysis. Node names from nvim-treesitter's cpp parser, checked 2026-12-04.
-- Block scopes like Lua. Types, namespaces and fields have node types of their own, so an `identifier` is a variable
-- (or a function name in a call). Fields: a name the function doesn't declare, or `this->name`, is the field.
--
-- Aliasing: `int& r = a;` and `int* p = &a;` make r and p point at a, so writes through them change a and reads of
-- them see a's writes. A `T&` range-for variable points at the container.
--
-- Calls: clangd's semantic tokens say which arguments a call can change (`usedAsMutableReference`,
-- `usedAsMutablePointer`), read from the tokens Neovim already holds for highlighting: no request, no wait. Without
-- them (no clangd, tests, VSNeo) every argument counts as maybe changed. Receivers (`v.push_back(x)`) carry no mark,
-- so a method call counts as maybe changing its object unless the method is a known query (size, find, begin...).

local core = require("utils.dataflow.core")
local range, keyword, named_child, span, union, with, statements =
  core.range, core.keyword, core.named_child, core.span, core.union, core.with, core.statements

---@type utils.dataflow.Rules
local R = { methods = {} }
---@class utils.dataflow.CppBuilder : utils.dataflow.Builder
---@field aliases table<utils.dataflow.Var, table<utils.dataflow.Var, true>> what a reference or pointer points at
local B = R.methods

R.functions = { function_definition = true, lambda_expression = true }

local EXITS = {
  return_statement = true,
  break_statement = true,
  continue_statement = true,
  goto_statement = true,
  throw_statement = true,
  co_return_statement = true,
}

-- Methods and functions known not to change their arguments or object. Anything else counts as maybe changing them,
-- unless clangd's tokens say otherwise.
local PURE = {}
for name in
  ([[
  abs at back begin c_str capacity cbegin cend compare contains count crbegin crend data empty end find find_first_of
  find_last_of front get length lower_bound max max_size min printf puts rbegin rend size starts_with ends_with strcmp
  strlen substr to_string upper_bound
]]):gmatch("%S+")
do
  PURE[name] = true
end

-- Where the declared name sits in a declarator, by declarator type.
local NESTED = {
  init_declarator = true,
  reference_declarator = true,
  pointer_declarator = true,
  array_declarator = true,
  attributed_declarator = true,
  parenthesized_declarator = true,
  function_declarator = true,
}

--- The variable node at the cursor: an `identifier`. Enough in C++, because types, namespaces and fields have node
--- types of their own (type_identifier, namespace_identifier, field_identifier): an identifier is a variable or a
--- function's name, and on a function's name the analysis finds no variable and does nothing.
---@param node TSNode
---@return TSNode?
function R.variable(node)
  return node:type() == "identifier" and node or nil
end

--- The identifier a declarator declares: `x` in `x`, `&x`, `*x`, `x[3]`, `x = 1`.
---@param node TSNode?
---@return TSNode?
local function declared(node)
  while node and NESTED[node:type()] do
    node = node:field("declarator")[1] or node:named_child(0)
  end
  return node and node:type() == "identifier" and node or nil
end

--- True when a declarator makes a reference or a pointer: `&x`, `*x`, `&&x`.
---@param node TSNode?
---@return boolean
local function points(node)
  while node and NESTED[node:type()] do
    if node:type() == "reference_declarator" or node:type() == "pointer_declarator" then
      return true
    end
    node = node:field("declarator")[1] or node:named_child(0)
  end
  return false
end

--- The variable an expression is rooted in: `a` for `a`, `a.b`, `a->b`, `a[i]`, `*a`, `&a`; `this` for `this->x`.
---@param node TSNode?
---@return TSNode?
local function base(node)
  if not node then
    return nil
  end
  local kind = node:type()
  if kind == "identifier" or kind == "this" then
    return node
  elseif kind == "field_expression" or kind == "subscript_expression" or kind == "pointer_expression" then
    return base(node:field("argument")[1])
  elseif kind == "parenthesized_expression" or kind == "cast_expression" then
    return base(node:field("value")[1] or node:named_child(node:named_child_count() - 1))
  end
end

--- The tokens Neovim's highlighter holds at an identifier, as clangd's view of it: true when clangd marks it as
--- passed to something that may change it, false when clangd has a token there without that mark, nil when there is
--- no clangd token to go by. A field so tests can stand in for it.
---@param source integer|string
---@param node TSNode
---@return boolean?
function R.mutation(source, node)
  if type(source) ~= "number" then
    return nil
  end
  local row, col, _, end_col = node:range()
  local ok, toks = pcall(vim.lsp.semantic_tokens.get_at_pos, source, row, col)
  if not ok or not toks then
    return nil
  end
  local seen = nil
  for _, tok in ipairs(toks) do
    local client = tok.client_id and vim.lsp.get_client_by_id(tok.client_id)
    -- Only clangd sets these modifiers, and a token must cover exactly this identifier: after an edit, the
    -- highlighter's tokens can lag behind the text for a moment.
    if client and client.name == "clangd" and tok.start_col == col and tok.end_col == end_col then
      local mods = tok.modifiers or {}
      if mods.usedAsMutableReference or mods.usedAsMutablePointer then
        return true
      end
      seen = false
    end
  end
  return seen
end

--- A field reached as `this->name`: the variable from outside the function with that name.
---@param name TSNode field_identifier
---@param u utils.dataflow.Unit
---@param write boolean
function B:field(name, u, write)
  local var = self:outer_var(self:text(name))
  self:occur(name, var, u, write)
  u.reads[var] = true
  if write then
    -- A field write changes part of the object: the old value of the rest still flows on.
    u.writes[var] = true
  end
end

--- A name declared in this function (not a field or global), or nil.
---@param name string
---@return utils.dataflow.Var?
function B:local_var(name)
  for i = #self.scopes, 1, -1 do
    if self.scopes[i][name] then
      return self.scopes[i][name]
    end
  end
end

--- Records that the variable declared by `decl` points at whatever `value` is rooted in.
---@param var utils.dataflow.Var
---@param value TSNode?
function B:alias(var, value)
  local root = base(value)
  local target = root and self.var_of[root:id()]
  if target and target ~= var then
    self.aliases = self.aliases or {}
    self.aliases[var] = self.aliases[var] or {}
    self.aliases[var][target] = true
  end
end

--- Reads in an expression, into `u`.
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:expr(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" then
    self:read(node, u)
  elseif kind == "this" then
    u.reads[self:outer_var("this")] = true
  elseif kind == "assignment_expression" then
    local left = node:field("left")[1]
    self:expr(node:field("right")[1], u)
    if self:text(node:field("operator")[1] or node) ~= "=" then
      -- `a += b`: the old value flows in.
      self:expr(left, u)
    end
    self:target(left, u)
  elseif kind == "update_expression" then
    local arg = node:field("argument")[1]
    self:expr(arg, u)
    self:target(arg, u)
  elseif kind == "call_expression" then
    self:call(node, u)
  elseif kind == "field_expression" then
    local arg = node:field("argument")[1]
    if arg and arg:type() == "this" then
      self:field(node:field("field")[1], u, false)
    else
      self:expr(arg, u)
    end
  elseif kind == "lambda_expression" then
    self:closure(node, u)
  elseif
    kind == "type_identifier"
    or kind == "namespace_identifier"
    or kind == "field_identifier"
    or kind == "type_descriptor"
    or kind == "template_argument_list"
    or kind == "primitive_type"
  then
    return
  else
    for child, field in node:iter_children() do
      if child:named() and field ~= "type" then
        self:expr(child, u)
      end
    end
  end
end

--- A call: everything in it is read. Each argument counts as maybe changed unless clangd says it can't be or the
--- function is a known query; the object of a method call counts as maybe changed unless the method is a query.
---@param node TSNode call_expression
---@param u utils.dataflow.Unit
function B:call(node, u)
  u.has_call = true
  local fn = node:field("function")[1]
  local name = fn
  while name and name:type() ~= "identifier" and name:type() ~= "field_identifier" do
    name = name:field("name")[1] or name:field("field")[1]
  end
  local pure = name ~= nil and PURE[self:text(name)] == true
  if fn and fn:type() == "field_expression" then
    self:expr(fn, u)
    if not pure then
      self:touch_node(base(fn), u)
    end
  elseif fn and fn:type() == "identifier" then
    -- a function, or a variable holding a lambda or function pointer
    self:read(fn, u)
  else
    self:expr(fn, u)
  end
  self:arguments(node:field("arguments")[1], u, pure)
end

--- A call's arguments: each is read, and a variable passed may come back changed. clangd's semantic tokens decide
--- when it has said (R.mutation: passed by non-const reference or pointer, or not); without them (no clangd, the
--- tests, VSNeo) the argument counts as changed unless the function is a known query (`pure`). Guessing "changed"
--- keeps the statement bright, which is the safe way to be wrong.
---@param list TSNode? argument_list or initializer_list
---@param u utils.dataflow.Unit
---@param pure boolean
function B:arguments(list, u, pure)
  for arg in statements(list) do
    self:expr(arg, u)
    local root = base(arg)
    if root and root:type() == "identifier" then
      local mutated = R.mutation(self.source, root)
      if mutated == nil then
        mutated = not pure
      end
      if mutated then
        self:touch_node(root, u)
      end
    end
  end
end

--- An assignment target: a variable, a field (`x` or `this->x`), or part of something (`a.b`, `a[i]`, `*p`, `p->x`).
---@param node TSNode?
---@param u utils.dataflow.Unit
function B:target(node, u)
  if not node then
    return
  end
  local kind = node:type()
  if kind == "identifier" then
    self:assign(node, u)
  elseif kind == "field_expression" and (node:field("argument")[1] or node):type() == "this" then
    self:field(node:field("field")[1], u, true)
  elseif kind == "parenthesized_expression" then
    self:target(node:named_child(0), u)
  else
    self:expr(node, u)
    self:touch_node(base(node), u, true)
  end
end

--- A lambda. Explicit `&x` captures and a `[&]` default may write back, later, when it runs; copies can't. Its reads
--- of outer variables count where it is written, in `u`.
---@param node TSNode lambda_expression
---@param u utils.dataflow.Unit
function B:closure(node, u)
  local by_ref, all_by_ref = {}, false
  local captures = node:field("captures")[1]
  for child in (captures and captures:iter_children() or function() end) do
    if child:type() == "lambda_default_capture" then
      all_by_ref = self:text(child) == "&"
    elseif child:type() == "identifier" then
      local prev = child:prev_sibling()
      local name = self:text(child)
      if prev and prev:type() == "&" then
        by_ref[name] = true
      end
      -- A capture names an outer variable: read it now.
      self:read(child, u)
    end
  end
  local before = union(u.writes)
  local outer = #self.scopes
  self:push()
  local decl = node:field("declarator")[1]
  self:params(decl and decl:field("parameters")[1], u)
  self:block(node:field("body")[1], { into = u })
  self:pop()
  local locals = self:closure_locals(u, outer)
  -- Writes to copies stay inside the lambda.
  for var in pairs(u.writes) do
    if not before[var] and not locals[var] and not all_by_ref and not by_ref[var.name] then
      u.writes[var], u.strong[var] = nil, nil
    end
  end
  self:closure_done(u, before, locals)
end

--- Declares parameters into the innermost scope. With `u`, they go into it (a lambda inside); without, each gets its
--- own unit, returned (the function being focused).
---@param list TSNode? parameter_list
---@param u? utils.dataflow.Unit
---@return utils.dataflow.Prog
function B:params(list, u)
  local entry = {}
  for p in statements(list) do
    local name = declared(p:field("declarator")[1])
    if name then
      local pu = u or self:unit({ range(p) }, {})
      self:declare(name, pu)
      if not u then
        table.insert(entry, { kind = "unit", unit = pu })
      end
    end
  end
  return entry
end

--- `int a = 1, *p = &a, &r = a;`, `auto [x, y] = pair;`, `Box box(a);`: values first, then the names; references
--- and pointers note what they point at.
---@param node TSNode declaration, condition declaration or for-range declarator owner
---@param u utils.dataflow.Unit
function B:declaration(node, u)
  for decl in statements(node) do
    local kind = decl:type()
    if kind == "init_declarator" then
      local value = decl:field("value")[1]
      local target = decl:field("declarator")[1]
      if value and (value:type() == "argument_list" or value:type() == "initializer_list") then
        -- `Box box(a)`, `Box box{a}`: a constructor call.
        u.has_call = true
        self:arguments(value, u, false)
      else
        self:expr(value, u)
      end
      self:bind(target, u, points(target) and value or nil)
    elseif kind == "function_declarator" then
      -- `Box box(a);` can parse as a function declaration: read any argument that is a local variable.
      for p in statements(decl:field("parameters")[1]) do
        for id in statements(p) do
          if id:type() == "type_identifier" and self:local_var(self:text(id)) then
            u.reads[self:local_var(self:text(id))] = true
          end
        end
      end
      local name = declared(decl)
      if name then
        self:declare(name, u)
      end
    elseif NESTED[kind] or kind == "identifier" or kind == "structured_binding_declarator" then
      self:bind(decl, u, nil)
    end
  end
end

--- Declares what a declarator names; `pointee` is the value a reference or pointer starts out pointing at.
---@param decl TSNode?
---@param u utils.dataflow.Unit
---@param pointee? TSNode
function B:bind(decl, u, pointee)
  if not decl then
    return
  end
  if decl:type() == "structured_binding_declarator" then
    for id in statements(decl) do
      if id:type() == "identifier" then
        self:declare(id, u)
      end
    end
    return
  end
  local name = declared(decl)
  if name then
    local var = self:declare(name, u)
    if pointee then
      self:alias(var, pointee)
    end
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

--- The statements of a body: a `{ }` block in its own scope, or a single statement.
---@param node TSNode?
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Prog
function B:block(node, ctx)
  local prog = {}
  if not node then
    return prog
  end
  local is_block = node:type() == "compound_statement"
  if is_block then
    self:push()
  end
  local single = not is_block
  local function next_child(iter)
    if single then
      single = false
      return node
    end
    return iter and iter() or nil
  end
  local iter = is_block and statements(node) or nil
  local child = next_child(iter)
  while child do
    local item = self:statement(child, ctx)
    table.insert(prog, item)
    if (child:type() == "if_statement" and self:exits(child)) or child:type() == "try_statement" then
      ctx = self:after_exit(ctx, item)
    end
    child = next_child(iter)
  end
  if is_block then
    self:pop()
  end
  return prog
end

--- True when a branch of the if can leave the enclosing block: return, break, continue, goto, throw.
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
    for stmt in statements(branch:type() == "compound_statement" and branch or nil) do
      if EXITS[stmt:type()] then
        return true
      end
    end
  end
  return false
end

--- One statement: blocks, ifs, loops, switches and trys get their own shape (they hold other statements); anything
--- else is one unit, faded or kept whole. A label or goto turns off program order for the whole function
--- (has_goto), since a jump can come from anywhere: every write then reaches every read, which keeps code bright.
---@param node TSNode
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:statement(node, ctx)
  local kind = node:type()
  if kind == "compound_statement" then
    return { kind = "block", body = self:block(node, ctx) }
  elseif kind == "if_statement" then
    return self:if_statement(node, ctx)
  elseif kind == "while_statement" or kind == "do_statement" then
    return self:loop(node, ctx)
  elseif kind == "for_statement" then
    return self:for_loop(node, ctx)
  elseif kind == "for_range_loop" then
    return self:range_for(node, ctx)
  elseif kind == "switch_statement" then
    return self:switch(node, ctx)
  elseif kind == "try_statement" then
    return self:try(node, ctx)
  elseif kind == "labeled_statement" then
    self.has_goto = true
    local inner = node:named_child(node:named_child_count() - 1)
    if inner and inner:type() ~= "statement_identifier" then
      return self:statement(inner, ctx)
    end
  end

  local u = self:stmt_unit(ctx, { range(node) })
  if kind == "declaration" then
    self:declaration(node, u)
  elseif kind == "goto_statement" then
    self.has_goto = true
  elseif kind ~= "labeled_statement" then
    -- expression statements, return, throw, and anything unknown (a macro): everything in it is read and assigned.
    self:expr(node, u)
  end
  return { kind = "unit", unit = u }
end

--- `if (cond)`, `if (auto x = f(); x)`, `while (cond)`, `switch (cond)`: the condition, with any declaration in it.
---@param clause TSNode?
---@param u utils.dataflow.Unit
function B:condition(clause, u)
  if not clause then
    return
  end
  if clause:type() ~= "condition_clause" then
    self:expr(clause, u)
    return
  end
  for child in statements(clause) do
    if child:type() == "declaration" or child:type() == "init_statement" then
      self:declaration(child, u)
    else
      self:expr(child, u)
    end
  end
end

--- An if. Its header unit is `if (...)` plus the braces and `else` around the branches: they fade with the
--- condition, so a faded if leaves no stray `{` `}` behind. A scope opens for the condition, which can declare
--- (`if (auto it = m.find(k); ...)`) and is visible in both branches. Inside a closure (ctx.into) there are no
--- headers: the closure is one unit.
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
  self:push()
  self:condition(node:field("condition")[1], header)
  local own = not into and header or nil
  local inner = { into = into, controls = with(ctx.controls, own) }
  local branches = { { body = self:block(consequence, inner) } }
  if alternative then
    -- `else if` is an if statement inside the else branch, so it depends on this condition too.
    table.insert(branches, { body = self:block(alternative, inner) })
  end
  self:pop()
  return { kind = "if", header = own, branches = branches, has_else = alternative ~= nil }
end

--- while and do-while. A do-while's header is two pieces, `do` and `while (...);`, at the two ends of the body, and
--- its kind is "repeat": the body runs once before the condition is read, which the flow pass must know (a write in
--- the body reaches the condition on the first pass, not only from the second).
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
  self:push()
  self:condition(node:field("condition")[1], header)
  local prog = self:block(body, { into = into, controls = with(ctx.controls, not into and header or nil) })
  self:pop()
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
    if init:type() == "declaration" then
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

--- `for (auto& x : xs)`: reads xs, declares x. A reference points at the container's elements.
---@param node TSNode for_range_loop
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:range_for(node, ctx)
  local into = ctx.into
  local body = node:field("body")[1]
  local right = node:field("right")[1]
  local header = self:stmt_unit(ctx, vim.list_extend({ span(node, keyword(node, ")")) }, braces(body)))
  self:push()
  self:expr(right, header)
  local decl = node:field("declarator")[1]
  self:bind(decl, header, points(decl) and right or nil)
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
  local header = self:stmt_unit(ctx, vim.list_extend({ span(node, node:field("condition")[1]) }, braces(body)))
  self:push()
  self:condition(node:field("condition")[1], header)
  local own = not into and header or nil
  local switch_controls = with(ctx.controls, own)
  local branches, has_else = {}, false
  for case in statements(body) do
    if case:type() == "case_statement" then
      local value = case:field("value")[1]
      local h
      local controls = switch_controls
      if value then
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
  end
  self:pop()
  return { kind = "if", header = own, branches = branches, has_else = has_else }
end

--- try and its catches. Each catch is a branch with its own header (the parameter it declares), and records whether
--- it can leave (any of EXITS: return, throw, break, continue, goto, co_return): then the code after the try runs only
--- when that catch didn't, and depends on it as on an if's condition (core's after_exit).
---@param node TSNode try_statement
---@param ctx utils.dataflow.Ctx
---@return utils.dataflow.Item
function B:try(node, ctx)
  local into = ctx.into
  local item = { kind = "try", body = self:block(node:field("body")[1], ctx), branches = {} }
  for clause in statements(node) do
    if clause:type() == "catch_clause" then
      local clause_body = clause:field("body")[1]
      local params = clause:field("parameters")[1]
      local h = self:stmt_unit(ctx, vim.list_extend({ span(clause, params) }, braces(clause_body)))
      self:push()
      self:params(params, h)
      -- The catch decides whether its body runs, like an if.
      local prog = self:block(clause_body, { into = into, controls = with(ctx.controls, not into and h or nil) })
      self:pop()
      table.insert(item.branches, {
        header = not into and h or nil,
        body = prog,
        exits = core.may_leave(clause_body, EXITS, R.functions),
      })
    end
  end
  return item
end

--- Reads and writes through references and pointers reach what they point at. Run after pass 1, once every alias is
--- known; follows chains (`int& r = a; int* p = &r;`).
function B:resolve_aliases()
  if not self.aliases then
    return
  end
  local function targets(var, seen)
    seen = seen or {}
    for target in pairs(self.aliases[var] or {}) do
      if not seen[target] then
        seen[target] = true
        targets(target, seen)
      end
    end
    return seen
  end
  for _, u in ipairs(self.units) do
    for var in pairs(union(u.reads)) do
      for target in pairs(targets(var)) do
        u.reads[target] = true
      end
    end
    for var in pairs(union(u.writes)) do
      for target in pairs(targets(var)) do
        core.touch(target, u)
      end
    end
  end
end

--- The parameters, as units of their own. They sit under declarators: a function returning a pointer or reference
--- (`int* f(int a)`, `T& f()`) wraps its function_declarator in pointer_ or reference_declarators, so the walk goes
--- down until it finds one (or a lambda's).
---@param b utils.dataflow.CppBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.entry(b, fn)
  local decl = fn:field("declarator")[1]
  while decl and decl:type() ~= "function_declarator" and decl:type() ~= "lambda_declarator" do
    decl = decl:field("declarator")[1]
  end
  return b:params(decl and decl:field("parameters")[1])
end

--- The body's statements, then references and pointers resolved, once the whole body is read: following a chain
--- (`int& r = a; int* p = &r;`) needs every alias known.
---@param b utils.dataflow.CppBuilder
---@param fn TSNode
---@return utils.dataflow.Prog
function R.body(b, fn)
  local prog = b:block(fn:field("body")[1], {})
  b:resolve_aliases()
  return prog
end

return R
