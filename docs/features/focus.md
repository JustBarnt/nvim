# Focus mode

Focus mode fades the parts of a function that neither feed the value under the cursor nor are fed by it, so the code
that matters to that value stands out. It is on by default: rest the cursor on a variable to read its flow, and use
`<leader>uf` to turn it off when you want the whole function plain.

The terminal only: in VSNeo, Visual Studio draws the text. It needs no language server; it reads the Treesitter tree.

Code: [`utils.focus`](../api/focus.md) (`lua/utils/focus.lua`, the editor side) and
[`utils.dataflow`](../api/dataflow.md) (`lua/utils/dataflow/`, the analysis, with one rules file per language). How
the analysis works inside is in [the architecture](../architecture.md#focus-mode-and-the-data-flow-analysis).

## Keys

| Key | What it does |
| --- | --- |
| `<leader>uf` | Turn focus mode off or on, in every buffer. A notification says which |

There is nothing else to press. With focus mode on, the fading follows the cursor in normal mode, 100 ms after it
stops.

## What fades

The analysis takes the function around the cursor and splits it into units: each parameter, each statement, and the
header of each loop or `if` on its own, so a header can fade while its body stays. A unit stays bright when the value
under the cursor flows to it or from it; every other unit fades, as an exact range, not a whole line. The places where
the variable under the cursor appears get the same background as an LSP reference.

Flowistry's example, in Lua, with the cursor on each name in turn:

```lua
local function union(set, other)
  local orig_len = #set
  for _, el in ipairs(other) do
    table.insert(set, el)
  end
  return orig_len ~= #set
end
```

| Cursor on | Fades |
| --- | --- |
| `set`, the parameter | `other`, the `for` line and its `end` |
| `other`, the parameter | `set`, `local orig_len = #set` |
| `orig_len`, in its `local` | `other`, the loop |
| `#set`, in the `return` | `local orig_len = #set` |

Three things show here:

- Flow runs through other variables: `other` reaches the `return` through `el` and `set`, so the loop and the
  `return` stay when the cursor is on `other`.
- It runs both ways: on `orig_len`, the `set` parameter stays because `orig_len` is computed from it.
- Order counts: on the last `#set`, `local orig_len = #set` fades, since it read `set` before the loop changed it.

Statements inside an `if` or a loop count as fed by its condition, so focusing the condition keeps the body, and a
guard such as `if not x then return end` keeps what follows it.

Nothing fades, and the fading clears, when the cursor is outside any function, on a word that isn't a variable (a
keyword, a field name, a string), or on the function's own name.

## Languages

Lua, PHP, C#, C, C++, JavaScript, TypeScript and TSX, and the scripts inside Svelte, HTML and PHP files: the analysis
uses the language at the cursor, so a `<script>` block gets the JavaScript rules. In any other filetype focus mode
does nothing.

C++ is the one language that reads a language server: when clangd has highlighted the buffer, its semantic tokens say
which call arguments a call can change (`int&`, `int*`), and the others don't count as changed. Without clangd the
rules guess, as below.

## When it can't tell

The analysis keeps code bright when it can't rule a flow out, since hiding a real flow is worse than showing an extra
line:

- A call may change the objects passed to it, and the object a method is called on, unless the call is known not to
  (`print`, `string.format`, `count`, `Contains`, `Math.*`, `includes`, `size` and the like, per language).
- A closure that assigns an outer variable may run at any call in the function, so every call counts as maybe
  changing that variable.
- After a `goto`, program order is unknown: every write of a variable reaches every read of it.

So a line can stay bright that a careful reader would skip, most often a call such as `log(x)` that only reads `x`.

## While you edit

- In insert mode the fading clears, since the code is changing under it, and comes back when you leave it.
- Leaving a buffer clears its fading.
- An error in the analysis shows once per session as a warning, and that buffer shows no fading for that position.

## Settings

Values on the module, set from Lua, or with `:lua` for one session.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.focus.enabled` | `true` | Whether focus mode is on; `<leader>uf` flips it |
| `utils.focus.delay` | `100` | Milliseconds the cursor rests before the fading is recomputed |
| `utils.focus.alpha` | `0.4` | How much of the text colour faded text keeps, blended toward the background |

The faded colour, `DataFlowDim`, is made from the colour scheme's `Normal` when focus mode starts and again on every
`:colorscheme`; with no colours in `Normal` (a terminal's defaults), it takes `Comment`'s look. A new `alpha` applies
once the colour is made again:

```lua
local focus = require("utils.focus")
focus.alpha = 0.25
focus.set_highlight()
```

## Not in this version

- More than one function: the analysis never leaves the function around the cursor, so a value passed to another
  function is followed only to the call.
- Fields as values of their own in Lua: `t.k` counts as `t`.
- A list of calls known not to change their arguments for every library: the lists cover each language's standard
  library and common methods only.
