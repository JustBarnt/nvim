# `utils.dataflow`

Information flow inside one function: which parts of it feed the value under the cursor, or are fed by it. Treesitter only, no language server. Spec: https://claude.ai/artifact/K8V3w8KkQzvuAWqZnXkDKT Where the rules can't tell (a call that may change its arguments, a goto), they keep code bright: showing an extra statement is better than hiding a real flow.

Three passes over the function around the cursor:

```text
  1. build (core.lua and the language's rules, <lang>.lua): split it into units (parameters, statements, loop and
     if headers), resolve every name to a variable, and note what each unit reads and writes;
  2. flow: reaching definitions, in program order, with loops run until nothing changes;
  3. slice: from the cursor, backward through what fed it and forward through what it feeds.
```

Source: `lua/utils/dataflow/init.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `rules`

`dataflow.rules(lang)`

The rules for a Treesitter language, or nil when it has none.

| Parameter | Type | Description |
| --- | --- | --- |
| `lang` | `string` |  |

- Returns `utils.dataflow.Rules?`

Defined at line 260.

### `analyze_tree`

`dataflow.analyze_tree(root, source, row, col, lang)`

Analyzes the function around (row, col). nil when there is nothing to focus: not on a variable, outside a function, or on the function's own name.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `TSNode` |  |
| `source` | `integer\|string` | buffer or text the tree was parsed from |
| `row` | `integer` | 0-based |
| `col` | `integer` | 0-based |
| `lang?` | `string` | Treesitter language of the tree, "lua" when nil |

- Returns `utils.dataflow.Result?`

Defined at line 273.

### `supports`

`dataflow.supports(buf)`

True for the filetypes with rules: Lua, PHP, C#, C++, C, JavaScript and TypeScript (with JSX), and the scripts in svelte and html.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `boolean`

Defined at line 362.

### `analyze`

`dataflow.analyze(buf, row, col)`

Analyzes the buffer at a position (0-based row and column). nil when there is nothing to focus or no parser. Uses the innermost language at the position, so a \<script> in svelte or html is analyzed as JavaScript.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `row` | `integer` |  |
| `col` | `integer` |  |

- Returns `utils.dataflow.Result?`

Defined at line 372.

## Internal functions

### `copy`

`copy(st)`

A state with its own tables, for one branch to change without the other branches or the code after them seeing it.

| Parameter | Type | Description |
| --- | --- | --- |
| `st` | `utils.dataflow.State` |  |

- Returns `utils.dataflow.State`

Defined at line 62.

### `merge`

`merge(a, b)`

Where two paths meet (after an if, around a loop): every write that reaches the end of either path reaches the code after it, so the sets are unioned per variable.

| Parameter | Type | Description |
| --- | --- | --- |
| `a` | `utils.dataflow.State` |  |
| `b` | `utils.dataflow.State` |  |

- Returns `utils.dataflow.State`

Defined at line 75.

### `weight`

`weight(st)`

How many (variable, write) pairs a state holds: exec_loop's test for "nothing changed". States around a loop only grow (merge only adds), so an equal count means an equal state, and counting is cheaper than comparing.

| Parameter | Type | Description |
| --- | --- | --- |
| `st` | `utils.dataflow.State` |  |

- Returns `integer`

Defined at line 87.

### `exec_unit`

`exec_unit(u, st)`

One unit in program order: it notes which writes reach each variable it reads, then its own writes take effect. A whole-value write (`x = ...`) replaces the writes that reached x; a partial one (`x.a = ...`, a call that may change x) joins them, since the earlier value still shows through.

| Parameter | Type | Description |
| --- | --- | --- |
| `u` | `utils.dataflow.Unit` |  |
| `st` | `utils.dataflow.State` |  |

Defined at line 102.

### `exec_loop`

`exec_loop(item, st)`

Runs a loop until the state entering it stops growing. Returns the state leaving it.

| Parameter | Type | Description |
| --- | --- | --- |
| `item` | `utils.dataflow.Item` |  |
| `st` | `utils.dataflow.State` |  |

- Returns `utils.dataflow.State`

Defined at line 121.

### `flow_insensitive`

`flow_insensitive(units)`

With a goto, program order isn't known: every write reaches every read of its variable.

| Parameter | Type | Description |
| --- | --- | --- |
| `units` | `utils.dataflow.Unit[]` |  |

Defined at line 190.

### `deps`

`deps(u)`

What a unit depends on: the headers deciding whether it runs, and every write reaching what it reads. The edges the slice walks backward.

| Parameter | Type | Description |
| --- | --- | --- |
| `u` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Unit[]`

Defined at line 213.

### `dependents`

`dependents(units)`

deps turned around: for each unit, the units that depend on it, built once so walking forward doesn't search every unit at each step.

| Parameter | Type | Description |
| --- | --- | --- |
| `units` | `utils.dataflow.Unit[]` |  |

- Returns `table<utils.dataflow.Unit, utils.dataflow.Unit[]>`

Defined at line 227.

### `reach`

`reach(seeds, next, into)`

Adds to `into` everything reachable from the seeds by `next` (deps backward, dependents forward). A unit already in `into` stops the walk there, which is also what ends the cycles a loop makes (a write in the body reaches the header that feeds it).

| Parameter | Type | Description |
| --- | --- | --- |
| `seeds` | `utils.dataflow.Unit[]` |  |
| `next` | `fun(u: utils.dataflow.Unit): utils.dataflow.Unit[]` |  |
| `into` | `table<utils.dataflow.Unit, true>` |  |

Defined at line 244.

## Types

### `utils.dataflow`

Defined at line 16.

### `utils.dataflow.Result`

| Field | Type | Description |
| --- | --- | --- |
| `faded` | `utils.dataflow.Range[]` | units outside the slice |
| `occurrences` | `utils.dataflow.Range[]` | every place the variable under the cursor appears in the function |

Defined at line 21.

### `utils.dataflow.State`

One of: `table<utils.dataflow.Var, table<utils.dataflow.Unit, true>>`.

Defined at line 57.
