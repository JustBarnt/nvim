# `utils.dataflow.lua`

Lua rules for the data flow analysis: what each construct reads and writes. Node names from the Lua parser bundled with Neovim. A field access (`t.k`, `t[i]`, `t:m`) counts as its base variable `t`.

Source: `lua/utils/dataflow/lua.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`lua.variable(node)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 55.

### `entry`

`lua.entry(b, fn)`

Parameters, `...`, and the implicit self of `function M:f()`: written once, at the start.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.LuaBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 355.

### `body`

`lua.body(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.LuaBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 386.

## Internal functions

### `pure`

`pure(name)`

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `boolean`

Defined at line 41.

### `base`

`base(node)`

The variable an expression is rooted in: `t` for `t`, `t.a.b`, `t[i]`, `t:m`; nil for anything else.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 62.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`. Calls count as maybe changing every argument and the receiver.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` | nil when the tree has no such part (a condition still being typed) |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 78.

### `B:closure`

`B:closure(node, u)`

A function inside the one being analyzed. Its reads and writes of outer variables count where it is written, in `u`; its own locals stay its own.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | function_declaration or function_definition |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 129.

### `exits`

`exits(node)`

True when a branch of the if statement can leave the enclosing block: a return, break or goto directly in it.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 152.

### `B:block`

`B:block(node, ctx)`

The statements of a block, in a new scope.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` | block; nil for an empty one (`if x then end` has no block node) |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 171.

### `B:statement`

`B:statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 191.

### `B:if_statement`

`B:if_statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 254.

### `B:loop`

`B:loop(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement, for_statement or repeat_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 291.

## Settings and values

### `functions`

Default: `{ function_declaration = true, function_definition = true }`

Defined at line 13.

## Types

### `utils.dataflow.LuaBuilder`

Defined at line 11.
