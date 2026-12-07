# `utils.dataflow.php`

PHP rules for the data flow analysis. Node names from nvim-treesitter's PHP parser, checked 2026-12-04. PHP keeps every variable for the whole function (no block scopes), so a name means one variable throughout. Closures say what they capture: `use ($a)` copies, `use (&$a)` may write back; arrow functions read what they mention. A property or element write (`$o->p = $v`, `$a[] = $v`) changes part of its base variable.

Source: `lua/utils/dataflow/php.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`php.variable(node)`

The variable node at the cursor: `$x` is a variable_name holding a `name` (`x`), and the cursor usually lands on the inner name, so it steps up to the variable_name. A static property (`self::$count`) is left out: it is the class's, not a variable of the function.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 68.

### `entry`

`php.entry(b, fn)`

Parameters, and what an anonymous function's `use` brings in: written once, at the start.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.PhpBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 600.

### `body`

`php.body(b, fn)`

The body's statements; an arrow function (`fn($x) => $x * 2`) is one expression, so one unit.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.PhpBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 623.

## Internal functions

### `B:lookup`

`B:lookup(name)`

One scope for the whole function. Names are local unless they're $this, a superglobal, or bound by `global`.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `utils.dataflow.Var`

Defined at line 86.

### `base`

`base(node)`

The variable an expression is rooted in: `$a` for `$a`, `$a[1]`, `$a->b`, `$a->m()`; nil for anything else.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 98.

### `call_name`

`call_name(self, callee)`

The function a call names, lowercase without a namespace, for the PURE list; nil when it isn't a plain name.

| Parameter | Type | Description |
| --- | --- | --- |
| `self` | `utils.dataflow.PhpBuilder` |  |
| `callee` | `TSNode?` |  |

- Returns `string?`

Defined at line 119.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`. Calls count as maybe changing their arguments and receiver.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 128.

### `B:captures`

`B:captures(node, params, u)`

The outer variables an arrow function's body mentions, read into `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `params` | `table<string, true>` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 207.

### `B:call`

`B:call(node, u)`

A call: everything in it is read; unless it's a known pure built-in, each argument's variable and the receiver may change.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 226.

### `B:target`

`B:target(node, u)`

An assignment target: a whole-value write to a variable, a partial one through an element or property, or a destructuring `[$a, $b] = ...`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 251.

### `braces`

`braces(body)`

The `{` and `}` of a compound body, so they fade with their header.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `utils.dataflow.Range[]`

Defined at line 284.

### `body_statements`

`body_statements(body)`

The statements of a branch body, whatever its form: a `{ }` block, the colon syntax (`if (...): ... endif;`, a colon_block), or one statement with no braces at all, which PHP allows like C. Lets `exits` look at every form the same way.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `fun(): TSNode?`

Defined at line 299.

### `exits`

`exits(node)`

True when an if statement has a branch that can leave the enclosing block: return, break, continue, goto, throw.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 315.

### `B:block`

`B:block(node, ctx)`

The statements of a body: a `{ }` block, a `: ... endif;` block, or a single statement.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 335.

### `B:statement`

`B:statement(node, ctx)`

One statement: blocks, ifs, switches, loops (foreach among them) and trys get their own shape; anything else is one unit. `unset($x)` is a write: it ends the variable's value, so later reads don't come from the writes before.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 352.

### `B:if_statement`

`B:if_statement(node, ctx)`

An if with its elseif chain. Each elseif has its own header, and a later branch depends on every earlier condition, as in Lua. No scope opens anywhere: PHP keeps a variable for the whole function, so one assigned in a branch is the same variable after the if.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 407.

### `B:switch`

`B:switch(node, ctx)`

`switch`: one branch per case.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | switch_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 443.

### `B:loop`

`B:loop(node, ctx)`

while, do-while and foreach. foreach's header reads the collection and writes the key and value each time round; `&$v` makes the value an alias of the elements, so writing it changes the collection. A do-while is a "repeat", whose body runs before the condition is read.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement, do_statement or foreach_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 488.

### `B:for_loop`

`B:for_loop(node, ctx)`

`for (init; cond; update)`: init runs once before the loop, the condition is the header, the update runs after the body each time. Their punctuation stays bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 536.

### `B:try`

`B:try(node, ctx)`

try, its catches and finally. A catch's variable is assigned, not declared: there are no block scopes, so it is the function's variable of that name, visible after the try. Whether a catch can leave uses CATCH_EXITS, which adds `throw`: an expression in PHP 8, found at any depth in the catch's body.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | try_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 571.

## Settings and values

### `functions`

Defined at line 16.

## Types

### `utils.dataflow.PhpBuilder`

| Field | Type | Description |
| --- | --- | --- |
| `globals` | `table<string, true>` | names bound to globals by `global $x` |

Defined at line 14.
