# `utils.dataflow.cs`

C# rules for the data flow analysis. Node names from nvim-treesitter's c_sharp parser, checked 2026-12-04. Block scopes like Lua. Fields: a name the method doesn't declare, or `this.name`, is the field, a variable from outside the method. Lambdas and local functions capture by reference, like Lua closures. `out` arguments are writes, `ref` arguments maybe-writes. Types appear as identifiers too, so type positions are skipped.

Source: `lua/utils/dataflow/cs.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `variable`

`cs.variable(node)`

The variable node at the cursor: an identifier, or a lambda's lone parameter written without parentheses (`x` in `x => x + 1`), which the grammar gives a node type of its own (implicit_parameter). Types are identifiers in C# too; on one the analysis finds no variable.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `TSNode?`

Defined at line 81.

### `entry`

`cs.entry(b, fn)`

The parameters, as units of their own: methods, constructors, local functions and lambdas all carry them in their own `parameters` field, so no declarator walk is needed as in C++. A setter's implicit `value` is added by B:params as a parameter with nothing to fade.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.CsBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 750.

### `body`

`cs.body(b, fn)`

The body's statements. An expression body (`int Area => w * h;`, `x => x + 1`) is one unit: there are no statements to fade apart, and the parameters it reads stay bright with it.

| Parameter | Type | Description |
| --- | --- | --- |
| `b` | `utils.dataflow.CsBuilder` |  |
| `fn` | `TSNode` |  |

- Returns `utils.dataflow.Prog`

Defined at line 759.

## Internal functions

### `operator`

`operator(node)`

The operator of an assignment or unary expression: its first unnamed child that isn't punctuation.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |

- Returns `string`

Defined at line 89.

### `on_this`

`on_this(node)`

True for `this.name`: a member access whose expression field holds the unnamed `this` token.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | member_access_expression |

- Returns `boolean`

Defined at line 101.

### `base`

`base(node)`

The variable an expression is rooted in: `a` for `a`, `a.b`, `a[i]`, `a?.b`; nil for anything else.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |

- Returns `TSNode?`

Defined at line 109.

### `B:field`

`B:field(name, u, write)`

A field reached as `this.name`: the variable from outside the method with that name.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |
| `write` | `boolean` |  |

Defined at line 134.

### `B:expr`

`B:expr(node, u)`

Reads in an expression, into `u`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 147.

### `B:pattern`

`B:pattern(node, u)`

A pattern: `is Foo f` and `case int n` declare; constants and nested values are read.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 210.

### `B:arguments`

`B:arguments(list, u, pure)`

Arguments: `out x` writes x, `ref x` maybe writes it, others are read and maybe changed (objects are references), unless the call is a known pure one.

| Parameter | Type | Description |
| --- | --- | --- |
| `list` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |
| `pure` | `boolean` |  |

Defined at line 229.

### `B:call`

`B:call(node, u)`

A call: what it reads, and what it may change. The receiver of a method call (`list.Add(x)`) may change unless the method is a known query (PURE_METHODS); a call on a static class (`Math.Max`, PURE_TYPES) has no receiver to change, since the class isn't a variable. C# has no clangd-style marks, so arguments follow `out`/`ref` and the same known queries (B:arguments).

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | invocation_expression |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 249.

### `B:target`

`B:target(node, u)`

An assignment target: a variable, a field (`x` or `this.x`), part of an object (`a.b`, `a[i]`), or a deconstruction `(a, b)` / `var (a, b)` / `out var x`.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 278.

### `B:closure`

`B:closure(node, u)`

A lambda, anonymous method or local function inside the one being analyzed. It captures by reference: its reads and writes of outer variables count where it is written, in `u`, and its writes only maybe happen.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 320.

### `B:params`

`B:params(fn, u)`

Declares a function's parameters into the innermost scope, written by `u`; returns one unit per parameter when `u` is nil (the function being focused).

| Parameter | Type | Description |
| --- | --- | --- |
| `fn` | `TSNode` |  |
| `u?` | `utils.dataflow.Unit` |  |

- Returns `utils.dataflow.Prog`

Defined at line 340.

### `braces`

`braces(body)`

The `{` and `}` of a block body, so they fade with their header.

| Parameter | Type | Description |
| --- | --- | --- |
| `body` | `TSNode?` |  |

- Returns `utils.dataflow.Range[]`

Defined at line 379.

### `B:block`

`B:block(node, ctx)`

The statements of a body: a `{ }` block in its own scope, or a single statement.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode?` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Prog`

Defined at line 393.

### `B:exits`

`B:exits(node)`

True when a branch of the if can leave the enclosing block: return, break, continue, goto, throw, yield.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |

- Returns `boolean`

Defined at line 428.

### `B:statement`

`B:statement(node, ctx)`

One statement: blocks, ifs, loops, foreach, switches and trys get their own shape; `using`, `lock` and `fixed` set up once and then run their body; anything else is one unit. A label turns off program order for the whole method (has_goto), as in C++.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` |  |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 451.

### `B:declaration`

`B:declaration(node, u)`

`int a = 1, b;` or `var (x, y) = pair;`: values first, then the names.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | variable_declaration |
| `u` | `utils.dataflow.Unit` |  |

Defined at line 519.

### `B:if_statement`

`B:if_statement(node, ctx)`

An if. Its header is `if (...)` with the braces and `else`, which fade together. Unlike C++ no scope opens for the condition: a pattern variable it declares (`if (x is Foo f)`) belongs to the enclosing block in C#, and is used after the if as often as inside it.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | if_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 543.

### `B:loop`

`B:loop(node, ctx)`

while and do-while, as in C++: a do-while's header is `do` and `while (...);` at the two ends of the body, and it is a "repeat", whose body runs once before the condition is read.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | while_statement or do_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 570.

### `B:for_loop`

`B:for_loop(node, ctx)`

`for (init; cond; update)`: init runs once before the loop, the condition is the header, the update runs after the body each time. Their punctuation stays bright.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | for_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 601.

### `B:foreach`

`B:foreach(node, ctx)`

foreach: the header reads the collection and writes the loop variable each time round, so what the body does with the variable depends on the collection. The variable lives in a scope of its own; a deconstruction (`foreach (var (k, v) in d)`) writes each of its names.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | foreach_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 642.

### `B:switch`

`B:switch(node, ctx)`

`switch`: one branch per section.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | switch_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 663.

### `B:try`

`B:try(node, ctx)`

try and its catches. A catch's header is `catch (E e) when (...)`: the exception variable it declares and the filter it reads both decide whether the body runs. A catch that can leave makes the code after the try depend on it (core's after_exit).

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `TSNode` | try_statement |
| `ctx` | `utils.dataflow.Ctx` |  |

- Returns `utils.dataflow.Item`

Defined at line 711.

## Settings and values

### `functions`

Defined at line 15.

## Types

### `utils.dataflow.CsBuilder`

Defined at line 13.
