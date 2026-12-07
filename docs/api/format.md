# `utils.format`

:FormatAs [filetype] and grF: format the selected lines as another filetype, for example XML or JSON inside a log file. Works with any formatter, whether or not it supports ranges: the lines are formatted on their own, in a scratch buffer of the chosen filetype, and the result replaces the selection.

Source: `lua/utils/format.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `filetypes`

`format.filetypes()`

Filetypes that have a formatter in conform's formatters_by_ft, sorted. These are the choices :FormatAs offers.

- Returns `string[]`

Defined at line 10.

### `format_lines`

`format.format_lines(lines, ft)`

Formats lines as a filetype, in a scratch buffer that is deleted afterwards.

| Parameter | Type | Description |
| --- | --- | --- |
| `lines` | `string[]` |  |
| `ft` | `string` |  |

- Returns `string[]?`: formatted
- Returns `string?`: err

Defined at line 22.

### `format_range`

`format.format_range(ft, line1, line2)`

Formats lines line1..line2 (1-based, inclusive) of the current buffer as ft. One undo step; on a formatter error the lines are left as they were.

| Parameter | Type | Description |
| --- | --- | --- |
| `ft` | `string` |  |
| `line1` | `integer` |  |
| `line2` | `integer` |  |

Defined at line 52.

### `setup`

`format.setup()`

:FormatAs {filetype}, over a range: formats the lines as another language (JSON inside a log, SQL in a string). Without an argument it asks which, from the filetypes conform has formatters for.

Defined at line 64.

## Types

### `utils.format`

Defined at line 6.
