# `utils.focus`

Focus mode: fades the parts of a function that neither feed nor are fed by the value under the cursor, so the code that matters stands out. The analysis is lua/utils/dataflow.lua; this is the editor side. On by default in every filetype the analysis supports; \<leader>uf toggles it everywhere. Terminal only: Visual Studio draws text in VSNeo.

Source: `lua/utils/focus.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `blend`

`focus.blend(fg, bg, alpha)`

`fg` moved toward `bg`: alpha 1 is fg, 0 is bg.

| Parameter | Type | Description |
| --- | --- | --- |
| `fg` | `integer` |  |
| `bg` | `integer` |  |
| `alpha` | `number` |  |

- Returns `string`

Defined at line 30.

### `set_highlight`

`focus.set_highlight()`

DataFlowDim from the colorscheme's Normal. Without colours in Normal (a terminal's defaults), Comment's look.

Defined at line 40.

### `clear`

`focus.clear(buf)`

Removes the buffer's fading. Does nothing for a buffer that no longer exists, as a scheduled call can outlive it.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 51.

### `render`

`focus.render(buf, result)`

Replaces the buffer's fading with `result` in one step, so nothing flickers in between. nil clears it.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `result` | `utils.dataflow.Result?` |  |

Defined at line 60.

### `update`

`focus.update(buf)`

Recomputes the fading for the cursor in the current window, if `buf` is still the one shown there. The analysis runs now, on the cursor as it is now, so a result can never belong to an older position.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 87.

### `schedule`

`focus.schedule(buf)`

Runs update once the cursor has rested for M.delay. Each call restarts the wait.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 110.

### `toggle`

`focus.toggle()`

Turns focus mode off or on in every buffer.

Defined at line 130.

### `setup`

`focus.setup()`

The faded colour, and the autocmds: recompute when the cursor rests or the text changes, clear in insert mode and when leaving the buffer, and drop a wiped buffer's timer. Called from init.lua in the terminal only.

Defined at line 148.

## Internal functions

### `rgb`

`rgb(hex)`

A colour from nvim_get_hl (0xRRGGBB) split into its channels, to blend each one separately.

| Parameter | Type | Description |
| --- | --- | --- |
| `hex` | `integer` |  |

- Returns `integer`: r
- Returns `integer`: g
- Returns `integer`: b

Defined at line 21.

## Settings and values

### `enabled`

Default: `true`

Defined at line 8.

### `delay`

How long the cursor rests before the fading is recomputed, in ms. A timer of its own: 'updatetime' stays as it is.

Default: `100`

Defined at line 10.

### `alpha`

How much of the text colour the faded text keeps, blended toward the background.

Default: `0.4`

Defined at line 12.

### `namespace`

Default: `ns`

Defined at line 185.

## Types

### `utils.focus`

Defined at line 6.
