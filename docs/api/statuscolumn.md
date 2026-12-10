# `utils.statuscolumn`

The status column, in place of Snacks': [debugger][sign][number][fold or git], each slot 2 cells. Snacks' had one slot per side, so a breakpoint and a diagnostic on the same line fought over it and only one showed; the debugger (breakpoints, the stopped arrow) now has a slot of its own. A click left of the number toggles a breakpoint (Utils.dap.column_click), anywhere else in the column moves to the line. Terminal only (lua/user/options.lua).

Source: `lua/utils/statuscolumn.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `kind`

`statuscolumn.kind(name)`

The kind of a sign, from its name or highlight group.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `utils.statuscolumn.Kind`

Defined at line 26.

### `buf_signs`

`statuscolumn.buf_signs(buf)`

The buffer's signs and letter marks by line.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `table<integer, utils.statuscolumn.Sign[]>`

Defined at line 46.

### `slot`

`statuscolumn.slot(text, hl)`

A 2-cell slot: the text cut or padded to 2 cells, in its highlight.

| Parameter | Type | Description |
| --- | --- | --- |
| `text?` | `string` |  |
| `hl?` | `string` |  |

- Returns `string`

Defined at line 104.

### `fold`

`statuscolumn.fold(lnum)`

The fold icon for the line: closed fold, or the start of an open one. Run in the window (folds are per window). A start is a rise in level, or Treesitter's ">" (its foldexpr marks every start, so two folds back to back at the same level still show two icons; it returns "0" in a buffer without Treesitter folds).

| Parameter | Type | Description |
| --- | --- | --- |
| `lnum` | `integer` |  |

- Returns `string?`: text
- Returns `string?`: hl

Defined at line 115.

### `get`

`statuscolumn.get()`

The column for v:lnum in g:statusline_winid: 'statuscolumn' is "%!v:lua.Utils.statuscolumn.get()".

- Returns `string`

Defined at line 133.

### `click`

`statuscolumn.click(minwid, clicks, button, mods)`

The column's click function: Utils.dap.column_click (left of the number toggles a breakpoint).

| Parameter | Type | Description |
| --- | --- | --- |
| `minwid` | `integer` |  |
| `clicks` | `integer` |  |
| `button` | `string` |  |
| `mods` | `string` |  |

Defined at line 175.

### `setup`

`statuscolumn.setup()`

Sets the column for every window, with its highlight (again after a colour scheme, which clears it).

Defined at line 180.

## Internal functions

### `top`

`top(signs, kinds)`

The highest-priority sign of `kinds` on the line, or nil.

| Parameter | Type | Description |
| --- | --- | --- |
| `signs` | `utils.statuscolumn.Sign[]` |  |
| `kinds` | `table<utils.statuscolumn.Kind, true>` |  |

- Returns `utils.statuscolumn.Sign?`

Defined at line 90.

## Settings and values

### `patterns`

Sign names (or highlight groups) by kind; anything else is a plain sign (diagnostics and the like).

Defined at line 18.

## Types

### `utils.statuscolumn`

Defined at line 7.

### `utils.statuscolumn.Kind`

One of: `"dap"|"git"|"sign"|"mark"`.

Defined at line 10.

### `utils.statuscolumn.Sign`

| Field | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |
| `hl?` | `string` |  |
| `priority` | `integer` |  |
| `kind` | `utils.statuscolumn.Kind` |  |

Defined at line 16.
