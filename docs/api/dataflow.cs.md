# `utils.dataflow.cs`

C# rules for the data flow analysis. Node names from nvim-treesitter's c_sharp parser, checked 2026-12-04. Block scopes like Lua. Fields: a name the method doesn't declare, or `this.name`, is the field, a variable from outside the method. Lambdas and local functions capture by reference, like Lua closures. `out` arguments are writes, `ref` arguments maybe-writes. Types appear as identifiers too, so type positions are skipped.

Source: `lua/utils/dataflow/cs.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`cs.variable(node)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 78.

### `entry`

`cs.entry(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.CsBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 726.

### `body`

`cs.body(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.CsBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 733.

## Internal functions

### `operator`

`operator(node)`

The operator of an assignment or unary expression: its first unnamed child that isn't punctuation.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `string`

Defined at line 86.

### `on_this`

`on_this(node)`

True for `this.name`: a member access whose expression field holds the unnamed `this` token.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | member_access_expression |

- Returns `boolean`

Defined at line 98.

### `base`

`base(node)`

The variable an expression is rooted in: `a` for `a`, `a.b`, `a[i]`, `a?.b`; nil for anything else.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 106.

### `B:field`

`B:field(name, u, write)`

A field reached as `this.name`: the variable from outside the method with that name.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |
| `write` | `boolean` |  |

Defined at line 131.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 144.

### `B:pattern`

`B:pattern(node, u)`

A pattern: `is Foo f` and `case int n` declare; constants and nested values are read.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 207.

### `B:arguments`

`B:arguments(list, u, pure)`

Arguments: `out x` writes x, `ref x` maybe writes it, others are read and maybe changed (objects are references), unless the call is a known pure one.

| Parameter | Type | Description |
| --- | --- | --- |
| `list` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |
| `pure` | `boolean` |  |

Defined at line 226.

### `B:call`

`B:call(node, u)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | invocation_expression |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 242.

### `B:target`

`B:target(node, u)`

An assignment target: a variable, a field (`x` or `this.x`), part of an object (`a.b`, `a[i]`), or a deconstruction `(a, b)` / `var (a, b)` / `out var x`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 271.

### `B:closure`

`B:closure(node, u)`

A lambda, anonymous method or local function inside the one being analyzed. It captures by reference: its reads and writes of outer variables count where it is written, in `u`, and its writes only maybe happen.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 313.

### `B:params`

`B:params(fn, u)`

Declares a function's parameters into the innermost scope, written by `u`; returns one unit per parameter when `u` is nil (the function being focused).

| Parameter | Type | Description |
| --- | --- | --- |
| `fn` | `TSNode` |  |
| `u?` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Prog`

Defined at line 333.

### `braces`

`braces(body)`

The `{` and `}` of a block body, so they fade with their header.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `utils.dataflow.Range[]`

Defined at line 372.

### `B:block`

`B:block(node, ctx)`

The statements of a body: a `{ }` block in its own scope, or a single statement.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 386.

### `B:exits`

`B:exits(node)`

True when a branch of the if can leave the enclosing block: return, break, continue, goto, throw, yield.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 421.

### `B:statement`

`B:statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 441.

### `B:declaration`

`B:declaration(node, u)`

`int a = 1, b;` or `var (x, y) = pair;`: values first, then the names.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | variable_declaration |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 509.

### `B:if_statement`

`B:if_statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 530.

### `B:loop`

`B:loop(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement or do_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 555.

### `B:for_loop`

`B:for_loop(node, ctx)`

`for (init; cond; update)`: init runs once before the loop, the condition is the header, the update runs after the body each time. Their punctuation stays bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 586.

### `B:foreach`

`B:foreach(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | foreach_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 624.

### `B:switch`

`B:switch(node, ctx)`

`switch`: one branch per section.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | switch_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 645.

### `B:try`

`B:try(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | try_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 690.

## Settings and values

### `functions`

Defined at line 15.

## Types

### `utils.dataflow.CsBuilder`

Defined at line 13.
