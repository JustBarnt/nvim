# `utils.dataflow.lua`

Lua rules for the data flow analysis: what each construct reads and writes. Node names from the Lua parser bundled with Neovim. A field access (`t.k`, `t[i]`, `t:m`) counts as its base variable `t`.

Source: `lua/utils/dataflow/lua.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`lua.variable(node)`

The variable node at the cursor: an identifier. A field's name (`k` in `t.k`) is an identifier too, but the rules never record it as a variable (a field access counts as its table, `t`), so on it the analysis finds nothing and focus does nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 61.

### `entry`

`lua.entry(b, fn)`

Parameters, `...`, and the implicit self of `function M:f()`: written once, at the start.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.LuaBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 370.

### `body`

`lua.body(b, fn)`

The body's statements. Lua has no expression-bodied functions, so unlike the other languages there is no one-unit case.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.LuaBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 403.

## Internal functions

### `pure`

`pure(name)`

Whether a call is known not to change the tables passed to it: the names in PURE, and anything in the string, math and utf8 libraries, which only take and return values. Any other call counts as maybe changing every table argument, which keeps code bright when unsure.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` | the called name as written: "string.format", "tostring" |

- Returns `boolean`

Defined at line 44.

### `base`

`base(node)`

The variable an expression is rooted in: `t` for `t`, `t.a.b`, `t[i]`, `t:m`; nil for anything else.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 68.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`. Calls count as maybe changing every argument and the receiver.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` | nil when the tree has no such part (a condition still being typed) |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 84.

### `B:closure`

`B:closure(node, u)`

A function inside the one being analyzed. Its reads and writes of outer variables count where it is written, in `u`; its own locals stay its own.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | function_declaration or function_definition |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 135.

### `exits`

`exits(node)`

True when a branch of the if statement can leave the enclosing block: a return, break or goto directly in it.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 158.

### `B:block`

`B:block(node, ctx)`

The statements of a block, in a new scope.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` | block; nil for an empty one (`if x then end` has no block node) |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 177.

### `B:statement`

`B:statement(node, ctx)`

One statement. `local` reads its values before declaring its names, because `local x = x` reads the x from before; an assignment to a field (`t.k = v`) changes part of `t`, so it reads `t` too. ifs, loops and `do` blocks get their own shape, a goto turns off program order for the whole function, and anything else is one unit.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 200.

### `B:if_statement`

`B:if_statement(node, ctx)`

An if with its elseif chain. The header is `if ... then` and the closing `end`; each elseif has a header of its own. A later branch runs only when every earlier condition was false, so it depends on all of them, not only on its own: the controls grow down the chain.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 266.

### `B:loop`

`B:loop(node, ctx)`

while, for (numeric and generic) and repeat. A for's header reads its range or iterator and declares the loop variables in a scope of their own. repeat ... until is a "repeat" (the body runs before the condition) and is the one loop whose condition sees the body's locals, so body and `until` share one scope.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement, for_statement or repeat_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 306.

## Settings and values

### `functions`

Default: `{ function_declaration = true, function_definition = true }`

Defined at line 13.

## Types

### `utils.dataflow.LuaBuilder`

Defined at line 11.
