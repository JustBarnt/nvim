# `utils.dataflow.js`

JavaScript and TypeScript rules for the data flow analysis (the javascript, typescript and tsx grammars share them). Node names from nvim-treesitter's parsers, checked 2026-12-04.

Scopes: `let`, `const` and `class` are block-scoped; `var` and function declarations belong to the whole function and are hoisted, so a name can be used above its `var`. Closures capture by reference, like Lua.

Calls: objects are passed by reference, so a call may change an object argument or the object a method is called on. It can't change a primitive (number, string, boolean...), so an argument known to be one isn't counted as written: from its TypeScript annotation (`n: number`) or its initial value (`let i = 0`). TypeScript's language server marks no argument mutation (probed 2026-12-04), so this comes from the tree alone. Type annotations are skipped as code.

Source: `lua/utils/dataflow/js.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`js.variable(node)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 90.

### `entry`

`js.entry(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.JsBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 794.

### `body`

`js.body(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.JsBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 803.

## Internal functions

### `is_type`

`is_type(node)`

Defined at line 43.

### `primitive_value`

`primitive_value(node)`

True when a value is a primitive whatever its operands: a literal, `!x`, `a + b`, `a < b`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `boolean`

Defined at line 114.

### `primitive_type`

`primitive_type(annotation, source)`

True when a TypeScript annotation names a primitive type (`: number`, `: string | undefined`).

| Parameter | Type | Description |
| --- | --- | --- |
| `annotation` | `TSNode?` |  |
| `source` | `integer\|string` |  |

- Returns `boolean`

Defined at line 134.

### `base`

`base(node)`

The variable node an expression is rooted in: `a` for `a`, `a.b`, `a?.b`, `a[i]`, `(a)`, `a!`; `x` for `this.x.y`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 150.

### `B:this_property`

`B:this_property(name, u, write)`

`this.name`: a variable from outside the function, one per property.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `TSNode` | property_identifier or private_property_identifier |
| `u` | `utils.dataflow.Unit` |  |
| `write` | `boolean` |  |

Defined at line 172.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 184.

### `B:call`

`B:call(node, u)`

A call: everything in it is read. An object argument counts as maybe changed, a primitive one can't be; the object a method is called on counts as maybe changed. Known queries change neither.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | call_expression or new_expression |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 247.

### `B:target`

`B:target(node, u)`

An assignment target: a variable, a property (`a.b`, `a[i]`, `this.x`), or a destructuring pattern.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 280.

### `B:pattern`

`B:pattern(node, u, primitive, var_scope)`

Declares every name a pattern binds: `a`, `{ a, b: c }`, `[a, ...rest]`, `a = 1`. `primitive` marks names known to hold a primitive.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |
| `primitive?` | `boolean` |  |
| `var_scope?` | `boolean` | declare in the function's scope (`var`) instead of the block's |

Defined at line 319.

### `B:hoist`

`B:hoist(node, scope)`

`var` names and function declarations belong to the whole function and can be used above where they appear: declare them up front, in the function's scope. Nested functions and classes keep their own.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `scope` | `table<string, utils.dataflow.Var>` | the function's scope |

Defined at line 356.

### `B:hoist_pattern`

`B:hoist_pattern(node, scope)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `scope` | `table<string, utils.dataflow.Var>` |  |

Defined at line 376.

### `B:closure`

`B:closure(node, u)`

A closure inside the function being analyzed: it captures by reference, so its reads and writes of outer variables count where it is written, in `u`, and its writes only maybe happen.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 399.

### `B:params`

`B:params(fn, u)`

Declares a function's parameters. With `u` they go into it (a closure inside); without, each gets its own unit, returned (the function being focused).

| Parameter | Type | Description |
| --- | --- | --- |
| `fn` | `TSNode` |  |
| `u?` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Prog`

Defined at line 420.

### `braces`

`braces(body)`

The `{` and `}` of a statement block, so they fade with their header.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `utils.dataflow.Range[]`

Defined at line 452.

### `B:block`

`B:block(node, ctx)`

The statements of a body: a `{ }` block in its own scope, or a single statement.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 466.

### `B:exits`

`B:exits(node)`

True when a branch of the if can leave the enclosing block: return, break, continue, throw.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 501.

### `B:declaration`

`B:declaration(node, u)`

`let a = 1, { b } = o;` (block-scoped) or `var c = 2;` (the function's).

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | lexical_declaration or variable_declaration |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 523.

### `B:statement`

`B:statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 545.

### `B:if_statement`

`B:if_statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 600.

### `B:loop`

`B:loop(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement or do_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 628.

### `B:for_loop`

`B:for_loop(node, ctx)`

`for (init; cond; increment)`: init runs once before the loop, the condition is the header, the increment runs after the body each time. Their punctuation stays bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 659.

### `B:for_in`

`B:for_in(node, ctx)`

`for (const x of xs)`, `for (k in obj)`: reads the collection, writes the loop variable (declared when it has a `let`, `const` or `var`).

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_in_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 700.

### `B:switch`

`B:switch(node, ctx)`

`switch`: one branch per case. A switch jumps straight to the matching label, so a case's statements depend on the switch and their own label, not on the labels above them.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | switch_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 723.

### `B:try`

`B:try(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | try_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 765.

## Settings and values

### `functions`

Defined at line 22.

## Types

### `utils.dataflow.JsBuilder`

Defined at line 20.
