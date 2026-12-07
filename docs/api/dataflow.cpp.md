# `utils.dataflow.cpp`

C++ rules for the data flow analysis. Node names from nvim-treesitter's cpp parser, checked 2026-12-04. Block scopes like Lua. Types, namespaces and fields have node types of their own, so an `identifier` is a variable (or a function name in a call). Fields: a name the function doesn't declare, or `this->name`, is the field.

Aliasing: `int& r = a;` and `int* p = &a;` make r and p point at a, so writes through them change a and reads of them see a's writes. A `T&` range-for variable points at the container.

Calls: clangd's semantic tokens say which arguments a call can change (`usedAsMutableReference`, `usedAsMutablePointer`), read from the tokens Neovim already holds for highlighting: no request, no wait. Without them (no clangd, tests, VSNeo) every argument counts as maybe changed. Receivers (`v.push_back(x)`) carry no mark, so a method call counts as maybe changing its object unless the method is a known query (size, find, begin...).

Source: `lua/utils/dataflow/cpp.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`cpp.variable(node)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 60.

### `mutation`

`cpp.mutation(source, node)`

The tokens Neovim's highlighter holds at an identifier, as clangd's view of it: true when clangd marks it as passed to something that may change it, false when clangd has a token there without that mark, nil when there is no clangd token to go by. A field so tests can stand in for it.

| Parameter | Type | Description |
| --- | --- | --- |
| `source` | `integer\|string` |  |
| `node` | `TSNode` |  |

- Returns `boolean?`

Defined at line 110.

### `entry`

`cpp.entry(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.CppBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 761.

### `body`

`cpp.body(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.CppBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 772.

## Internal functions

### `declared`

`declared(node)`

The identifier a declarator declares: `x` in `x`, `&x`, `*x`, `x[3]`, `x = 1`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 67.

### `points`

`points(node)`

True when a declarator makes a reference or a pointer: `&x`, `*x`, `&&x`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `boolean`

Defined at line 77.

### `base`

`base(node)`

The variable an expression is rooted in: `a` for `a`, `a.b`, `a->b`, `a[i]`, `*a`, `&a`; `this` for `this->x`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 90.

### `B:field`

`B:field(name, u, write)`

A field reached as `this->name`: the variable from outside the function with that name.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `TSNode` | field_identifier |
| `u` | `utils.dataflow.Unit` |  |
| `write` | `boolean` |  |

Defined at line 139.

### `B:local_var`

`B:local_var(name)`

A name declared in this function (not a field or global), or nil.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `utils.dataflow.Var?`

Defined at line 152.

### `B:alias`

`B:alias(var, value)`

Records that the variable declared by `decl` points at whatever `value` is rooted in.

| Parameter | Type | Description |
| --- | --- | --- |
| `var` | `utils.dataflow.Var` |  |
| `value` | `TSNode?` |  |

Defined at line 163.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 176.

### `B:call`

`B:call(node, u)`

A call: everything in it is read. Each argument counts as maybe changed unless clangd says it can't be or the function is a known query; the object of a method call counts as maybe changed unless the method is a query.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | call_expression |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 230.

### `B:arguments`

`B:arguments(list, u, pure)`

| Parameter | Type | Description |
| --- | --- | --- |
| `list` | `TSNode?` | argument_list or initializer_list |
| `u` | `utils.dataflow.Unit` |  |
| `pure` | `boolean` |  |

Defined at line 255.

### `B:target`

`B:target(node, u)`

An assignment target: a variable, a field (`x` or `this->x`), or part of something (`a.b`, `a[i]`, `*p`, `p->x`).

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 274.

### `B:closure`

`B:closure(node, u)`

A lambda. Explicit `&x` captures and a `[&]` default may write back, later, when it runs; copies can't. Its reads of outer variables count where it is written, in `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | lambda_expression |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 295.

### `B:params`

`B:params(list, u)`

Declares parameters into the innermost scope. With `u`, they go into it (a lambda inside); without, each gets its own unit, returned (the function being focused).

| Parameter | Type | Description |
| --- | --- | --- |
| `list` | `TSNode?` | parameter_list |
| `u?` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Prog`

Defined at line 333.

### `B:declaration`

`B:declaration(node, u)`

`int a = 1, *p = &a, &r = a;`, `auto [x, y] = pair;`, `Box box(a);`: values first, then the names; references and pointers note what they point at.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | declaration, condition declaration or for-range declarator owner |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 352.

### `B:bind`

`B:bind(decl, u, pointee)`

Declares what a declarator names; `pointee` is the value a reference or pointer starts out pointing at.

| Parameter | Type | Description |
| --- | --- | --- |
| `decl` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |
| `pointee?` | `TSNode` |  |

Defined at line 389.

### `braces`

`braces(body)`

The `{` and `}` of a compound body, so they fade with their header.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `utils.dataflow.Range[]`

Defined at line 413.

### `B:block`

`B:block(node, ctx)`

The statements of a body: a `{ }` block in its own scope, or a single statement.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 427.

### `B:exits`

`B:exits(node)`

True when a branch of the if can leave the enclosing block: return, break, continue, goto, throw.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 463.

### `B:statement`

`B:statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 485.

### `B:condition`

`B:condition(clause, u)`

`if (cond)`, `if (auto x = f(); x)`, `while (cond)`, `switch (cond)`: the condition, with any declaration in it.

| Parameter | Type | Description |
| --- | --- | --- |
| `clause` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 524.

### `B:if_statement`

`B:if_statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 544.

### `B:loop`

`B:loop(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement or do_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 574.

### `B:for_loop`

`B:for_loop(node, ctx)`

`for (init; cond; update)`: init runs once before the loop, the condition is the header, the update runs after the body each time. Their punctuation stays bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 607.

### `B:range_for`

`B:range_for(node, ctx)`

`for (auto& x : xs)`: reads xs, declares x. A reference points at the container's elements.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_range_loop |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 646.

### `B:switch`

`B:switch(node, ctx)`

`switch`: one branch per case. A switch jumps straight to the matching label, so a case's statements depend on the switch and their own label, not on the labels above them.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | switch_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 665.

### `B:try`

`B:try(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | try_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 705.

### `B:resolve_aliases`

`B:resolve_aliases()`

Reads and writes through references and pointers reach what they point at. Run after pass 1, once every alias is known; follows chains (`int& r = a; int* p = &r;`).

Defined at line 730.

## Settings and values

### `functions`

Default: `{ function_definition = true, lambda_expression = true }`

Defined at line 23.

## Types

### `utils.dataflow.CppBuilder`

| Field | Type | Description |
| --- | --- | --- |
| `aliases` | `table<utils.dataflow.Var, table<utils.dataflow.Var, true>>` | what a reference or pointer points at |

Defined at line 21.
