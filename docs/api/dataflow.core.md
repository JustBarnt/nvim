# `utils.dataflow.core`

The parts of pass 1 every language shares: units, variables, occurrences, writes, and the helpers the language rules build on. A language's rules (lua/utils/dataflow/\<lang>.lua) add methods to the builder; see init.lua for the passes.

Source: `lua/utils/dataflow/core.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `range`

`core.range(node)`

A node's range as a plain table, the shape the result's faded ranges and occurrences take: the caller turns them into extmarks, and a table outlives the tree (a TSNode is only valid until the next parse).

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `utils.dataflow.Range`

Defined at line 46.

### `keyword`

`core.keyword(node, kind, last)`

The first unnamed child of a given type: a keyword or punctuation such as `then`, `end`, `{`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `kind` | `string` |  |
| `last?` | `boolean` | the last such child instead of the first |

- Returns `TSNode?`

Defined at line 56.

### `named_child`

`core.named_child(node, kind)`

The first named child of a type. For grammars that don't give the child a field name (a body, a condition), where node:field() can't find it.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `kind` | `string` |  |

- Returns `TSNode?`

Defined at line 74.

### `span`

`core.span(node, upto)`

From the start of `node` to the end of `upto` (a keyword or a child): a header such as `if x then` or `while ($x)`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `upto` | `TSNode?` |  |

- Returns `utils.dataflow.Range`

Defined at line 86.

### `union`

`core.union(a, b)`

A new set with the keys of both. New, never `a` changed: the sets passed here are shared (one state flows into several branches), and changing one in place would change it for the others too.

| Parameter | Type | Description |
| --- | --- | --- |
| `a` | `table` |  |
| `b` | `table?` |  |

- Returns `table`

Defined at line 97.

### `with`

`core.with(list, ...)`

A controls list with more headers on the end, as a new list: the statements inside an if get the outer list plus the if's header, while the statements after it keep the outer list as it was. nil headers are skipped, so a rule can pass an optional one (an else with no condition) without checking.

| Parameter | Type | Description |
| --- | --- | --- |
| `list` | `utils.dataflow.Unit[]?` |  |
| `...` | `utils.dataflow.Unit?` |  |

- Returns `utils.dataflow.Unit[]`

Defined at line 114.

### `statements`

`core.statements(node)`

Iterates the named children of a node, comments left out; nothing for nil.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `fun(): TSNode?`

Defined at line 128.

### `may_leave`

`core.may_leave(node, exits, functions)`

True when an exit is anywhere in the code, nested functions left out. A break in a loop inside it counts too: rare, and it only keeps code bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `exits` | `table<string, true>` | node types that leave: return, break, throw... |
| `functions` | `table<string, true>` | the language's function node types |

- Returns `boolean`

Defined at line 152.

### `builder`

`core.builder(source, rules)`

A builder for one analysis. Methods are looked up in the language's rules first, then the shared Builder: a language can replace a shared method (how it declares, how it walks a statement) without the core knowing.

| Parameter | Type | Description |
| --- | --- | --- |
| `source` | `integer\|string` | the buffer, or the text the tree was parsed from (the tests parse strings) |
| `rules` | `utils.dataflow.Rules` |  |

- Returns `utils.dataflow.Builder`

Defined at line 189.

### `touch`

`core.touch(var, u)`

A partial write: a field of the variable changes, or a call may change it. The old value still flows into the new one, so the unit reads it too.

| Parameter | Type | Description |
| --- | --- | --- |
| `var` | `utils.dataflow.Var?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 326.

## Internal functions

### `Builder:unit`

`Builder:unit(ranges, controls)`

A new unit: the smallest piece that fades or stays as one (a statement, a parameter, a loop header). Ranges rather than one node, because a unit can be scattered: an if's header is `if x then`, without its body.

| Parameter | Type | Description |
| --- | --- | --- |
| `ranges` | `utils.dataflow.Range[]` |  |
| `controls` | `utils.dataflow.Unit[]` |  |

- Returns `utils.dataflow.Unit`

Defined at line 215.

### `Builder:stmt_unit`

`Builder:stmt_unit(ctx, ranges)`

A unit for a statement, or the closure's unit when inside one.

| Parameter | Type | Description |
| --- | --- | --- |
| `ctx` | `utils.dataflow.Ctx` |  |
| `ranges` | `utils.dataflow.Range[]` |  |

- Returns `utils.dataflow.Unit`

Defined at line 225.

### `Builder:push`

`Builder:push()`

Opens a block scope. Names are resolved while walking, so the rules push and pop as they enter and leave blocks: a name declared inside a block is a different variable from one of the same name outside it.

Defined at line 231.

### `Builder:pop`

`Builder:pop()`

Closes the innermost block scope (see push).

Defined at line 236.

### `Builder:text`

`Builder:text(node)`

A node's text: what names are compared by. From the builder's source, so it works for a buffer and for the text of an injected language alike.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `string`

Defined at line 244.

### `Builder:lookup`

`Builder:lookup(name)`

The variable a name means here: the innermost scope that has it, else a name from outside the function.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `utils.dataflow.Var`

Defined at line 251.

### `Builder:outer_var`

`Builder:outer_var(name)`

The variable for a name declared outside the function (a global, an upvalue, $this), one per name: every use of it in the function must be the same variable for its writes to reach its reads.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `utils.dataflow.Var`

Defined at line 265.

### `Builder:occur`

`Builder:occur(node, var, u, write)`

Records that a variable appears at `node`, in unit `u`: the cursor is later matched against these by node id, to know which variable it is on, which unit to slice from, and whether that spot writes or reads.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `var` | `utils.dataflow.Var` |  |
| `u` | `utils.dataflow.Unit` |  |
| `write` | `boolean` |  |

Defined at line 276.

### `Builder:read`

`Builder:read(node, u)`

A read of the variable at `node`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Var`

Defined at line 290.

### `Builder:declare`

`Builder:declare(node, u)`

Declares a new variable in the innermost scope: written by `u`, replacing any value.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Var`

Defined at line 301.

### `Builder:assign`

`Builder:assign(node, u)`

A whole-value write to an existing variable: `x = ...`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Var`

Defined at line 314.

### `Builder:touch_node`

`Builder:touch_node(root, u, site)`

A partial write through the variable node at `root`, which the expression walk has already read.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |
| `site?` | `boolean` | the cursor on it counts as a write (an assignment target), not a read (a call argument) |

Defined at line 337.

### `Builder:closure_locals`

`Builder:closure_locals(u, outer)`

The closure's own variables among what it wrote: those not visible outside it. Asked this way round because its block scopes are closed by the time it is done, so its locals can't be listed from self.scopes.

| Parameter | Type | Description |
| --- | --- | --- |
| `u` | `utils.dataflow.Unit` |  |
| `outer` | `integer` | how many scopes were open outside the closure |

- Returns `table<utils.dataflow.Var, true>`

Defined at line 351.

### `Builder:closure_done`

`Builder:closure_done(u, before, locals)`

After a closure was walked into `u`: its writes to outer variables only maybe happen (it runs later, or never), and any call in the function may be the one running it (see calls_run_closures).

| Parameter | Type | Description |
| --- | --- | --- |
| `u` | `utils.dataflow.Unit` |  |
| `before` | `table<utils.dataflow.Var, true>` | u.writes before the closure |
| `locals` | `table<utils.dataflow.Var, true>` | the closure's own variables |

Defined at line 370.

### `Builder:calls_run_closures`

`Builder:calls_run_closures()`

Any call might run a closure that writes an outer variable, so each unit with a call maybe writes all of them, from what the call reads. Run after pass 1, once every closure is known.

Defined at line 382.

### `Builder:after_exit`

`Builder:after_exit(ctx, item)`

The context for the statements after an early exit (`if not x then return end`): whether they run depends on that condition, the same as for statements inside an if. After a try, each catch that can leave decides it the same way: what follows runs only when nothing was caught there.

| Parameter | Type | Description |
| --- | --- | --- |
| `ctx` | `utils.dataflow.Ctx` |  |
| `item` | `utils.dataflow.Item` |  |

- Returns `utils.dataflow.Ctx`

Defined at line 398.

## Types

### `utils.dataflow.Range`

One of: `{ [1]: integer, [2]: integer, [3]: integer, [4]: integer } 0-based, end column exclusive`.

Defined at line 5.

### `utils.dataflow.Var`

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

Defined at line 8.

### `utils.dataflow.Unit`

| Field | Type | Description |
| --- | --- | --- |
| `ranges` | `utils.dataflow.Range[]` | what fades when the unit is outside the slice |
| `reads` | `table<utils.dataflow.Var, true>` |  |
| `writes` | `table<utils.dataflow.Var, true>` |  |
| `strong` | `table<utils.dataflow.Var, true>` | writes that replace the value; the others change part of it |
| `controls` | `utils.dataflow.Unit[]` | the if, loop and case headers deciding whether it runs |
| `defs` | `table<utils.dataflow.Var, table<utils.dataflow.Unit, true>>` | per read variable, the writes reaching it |
| `has_call?` | `boolean` | contains a call, which may run a closure |

Defined at line 17.

### `utils.dataflow.Ctx`

| Field | Type | Description |
| --- | --- | --- |
| `into?` | `utils.dataflow.Unit` | inside a closure: everything goes into this unit |
| `controls?` | `utils.dataflow.Unit[]` |  |

Defined at line 21.

### `utils.dataflow.Item`

| Field | Type | Description |
| --- | --- | --- |
| `kind` | `"unit"\|"if"\|"loop"\|"repeat"\|"block"\|"try"` |  |
| `unit?` | `utils.dataflow.Unit` |  |
| `header?` | `utils.dataflow.Unit` |  |
| `branches?` | `{ header?: utils.dataflow.Unit, body: utils.dataflow.Prog, exits?: boolean }[]` | if: in order; try: the catches, `exits` when one can leave (see may_leave) |
| `has_else?` | `boolean` |  |
| `body?` | `utils.dataflow.Prog` |  |
| `finally?` | `utils.dataflow.Prog` |  |

Defined at line 31.

### `utils.dataflow.Prog`

One of: `utils.dataflow.Item[]`.

Defined at line 31.

### `utils.dataflow.Rules`

What a language's rules provide (lua/utils/dataflow/\<lang>.lua).

| Field | Type | Description |
| --- | --- | --- |
| `functions` | `table<string, true>` | node types that are functions; the analysis covers the smallest around the cursor |
| `methods` | `table<string, function>` | builder methods for this language |
| `variable` | `fun(node: TSNode): TSNode?` | the variable node at the cursor, or nil when it isn't on one |
| `entry` | `fun(b: utils.dataflow.Builder, fn: TSNode): utils.dataflow.Prog` | parameters and implicit names |
| `body` | `fun(b: utils.dataflow.Builder, fn: TSNode): utils.dataflow.Prog` |  |

Defined at line 39.

### `utils.dataflow.Builder`

| Field | Type | Description |
| --- | --- | --- |
| `source` | `integer\|string` |  |
| `rules` | `utils.dataflow.Rules` |  |
| `units` | `utils.dataflow.Unit[]` |  |
| `scopes` | `table<string, utils.dataflow.Var>[]` |  |
| `outer` | `table<string, utils.dataflow.Var>` | names from outside the function: globals, upvalues, $this |
| `var_of` | `table<integer, utils.dataflow.Var>` | variable node id to its variable |
| `unit_of` | `table<integer, utils.dataflow.Unit>` | variable node id to the unit it appears in |
| `write_site` | `table<integer, true>` | variable node ids that are written there |
| `whole_var` | `table<integer, true>` | variable node ids that stand for the whole variable: a declaration without a value |
| `occurrences` | `table<utils.dataflow.Var, TSNode[]>` |  |
| `closure_writes` | `table<utils.dataflow.Var, true>` | outer variables some closure in the function may write |
| `has_goto` | `boolean` |  |

Defined at line 182.
