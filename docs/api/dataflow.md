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

Defined at line 244.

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

Defined at line 257.

### `supports`

`dataflow.supports(buf)`

True for the filetypes with rules: Lua, PHP, C#, C++, C, JavaScript and TypeScript (with JSX), and the scripts in svelte and html.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `boolean`

Defined at line 346.

### `analyze`

`dataflow.analyze(buf, row, col)`

Analyzes the buffer at a position (0-based row and column). nil when there is nothing to focus or no parser. Uses the innermost language at the position, so a \<script> in svelte or html is analyzed as JavaScript.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `row` | `integer` |  |
| `col` | `integer` |  |

- Returns `utils.dataflow.Result?`

Defined at line 356.

## Internal functions

### `copy`

`copy(st)`

| Parameter | Type | Description |
| --- | --- | --- |
| `st` | `utils.dataflow.State` |  |

- Returns `utils.dataflow.State`

Defined at line 60.

### `merge`

`merge(a, b)`

| Parameter | Type | Description |
| --- | --- | --- |
| `a` | `utils.dataflow.State` |  |
| `b` | `utils.dataflow.State` |  |

- Returns `utils.dataflow.State`

Defined at line 71.

### `weight`

`weight(st)`

| Parameter | Type | Description |
| --- | --- | --- |
| `st` | `utils.dataflow.State` |  |

- Returns `integer`

Defined at line 81.

### `exec_unit`

`exec_unit(u, st)`

| Parameter | Type | Description |
| --- | --- | --- |
| `u` | `utils.dataflow.Unit` |  |
| `st` | `utils.dataflow.State` |  |

Defined at line 93.

### `exec_loop`

`exec_loop(item, st)`

Runs a loop until the state entering it stops growing. Returns the state leaving it.

| Parameter | Type | Description |
| --- | --- | --- |
| `item` | `utils.dataflow.Item` |  |
| `st` | `utils.dataflow.State` |  |

- Returns `utils.dataflow.State`

Defined at line 112.

### `flow_insensitive`

`flow_insensitive(units)`

With a goto, program order isn't known: every write reaches every read of its variable.

| Parameter | Type | Description |
| --- | --- | --- |
| `units` | `utils.dataflow.Unit[]` |  |

Defined at line 181.

### `deps`

`deps(u)`

| Parameter | Type | Description |
| --- | --- | --- |
| `u` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Unit[]`

Defined at line 202.

### `dependents`

`dependents(units)`

| Parameter | Type | Description |
| --- | --- | --- |
| `units` | `utils.dataflow.Unit[]` |  |

- Returns `table<utils.dataflow.Unit, utils.dataflow.Unit[]>`

Defined at line 214.

### `reach`

`reach(seeds, next, into)`

| Parameter | Type | Description |
| --- | --- | --- |
| `seeds` | `utils.dataflow.Unit[]` |  |
| `next` | `fun(u: utils.dataflow.Unit): utils.dataflow.Unit[]` |  |
| `into` | `table<utils.dataflow.Unit, true>` |  |

Defined at line 228.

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
