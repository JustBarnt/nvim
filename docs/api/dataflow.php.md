# `utils.dataflow.php`

PHP rules for the data flow analysis. Node names from nvim-treesitter's PHP parser, checked 2026-12-04. PHP keeps every variable for the whole function (no block scopes), so a name means one variable throughout. Closures say what they capture: `use ($a)` copies, `use (&$a)` may write back; arrow functions read what they mention. A property or element write (`$o->p = $v`, `$a[] = $v`) changes part of its base variable.

Source: `lua/utils/dataflow/php.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`php.variable(node)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 65.

### `entry`

`php.entry(b, fn)`

Parameters, and what an anonymous function's `use` brings in: written once, at the start.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.PhpBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 583.

### `body`

`php.body(b, fn)`

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.PhpBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 605.

## Internal functions

### `B:lookup`

`B:lookup(name)`

One scope for the whole function. Names are local unless they're $this, a superglobal, or bound by `global`.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `utils.dataflow.Var`

Defined at line 83.

### `base`

`base(node)`

The variable an expression is rooted in: `$a` for `$a`, `$a[1]`, `$a->b`, `$a->m()`; nil for anything else.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 95.

### `call_name`

`call_name(self, callee)`

The function a call names, lowercase without a namespace, for the PURE list; nil when it isn't a plain name.

| Parameter | Type | Description |
| --- | --- | --- |
| `self` | `utils.dataflow.PhpBuilder` |  |
| `callee` | `TSNode?` |  |

- Returns `string?`

Defined at line 116.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`. Calls count as maybe changing their arguments and receiver.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 125.

### `B:captures`

`B:captures(node, params, u)`

The outer variables an arrow function's body mentions, read into `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `params` | `table<string, true>` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 204.

### `B:call`

`B:call(node, u)`

A call: everything in it is read; unless it's a known pure built-in, each argument's variable and the receiver may change.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 223.

### `B:target`

`B:target(node, u)`

An assignment target: a whole-value write to a variable, a partial one through an element or property, or a destructuring `[$a, $b] = ...`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 248.

### `braces`

`braces(body)`

The `{` and `}` of a compound body, so they fade with their header.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `utils.dataflow.Range[]`

Defined at line 281.

### `body_statements`

`body_statements(body)`

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `fun(): TSNode?`

Defined at line 293.

### `exits`

`exits(node)`

True when an if statement has a branch that can leave the enclosing block: return, break, continue, goto, throw.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 309.

### `B:block`

`B:block(node, ctx)`

The statements of a body: a `{ }` block, a `: ... endif;` block, or a single statement.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 329.

### `B:statement`

`B:statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 344.

### `B:if_statement`

`B:if_statement(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 396.

### `B:switch`

`B:switch(node, ctx)`

`switch`: one branch per case.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | switch_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 432.

### `B:loop`

`B:loop(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement, do_statement or foreach_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 474.

### `B:for_loop`

`B:for_loop(node, ctx)`

`for (init; cond; update)`: init runs once before the loop, the condition is the header, the update runs after the body each time. Their punctuation stays bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 522.

### `B:try`

`B:try(node, ctx)`

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | try_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 554.

## Settings and values

### `functions`

Defined at line 16.

## Types

### `utils.dataflow.PhpBuilder`

| Field | Type | Description |
| --- | --- | --- |
| `globals` | `table<string, true>` | names bound to globals by `global $x` |

Defined at line 14.
