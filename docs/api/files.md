# `utils.files`

Line counts and line ranges of files on disk, read in chunks and never whole, for the picker's preview of files too big to load (lua/plugins/ui/snacks.lua).

Source: `lua/utils/files.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `line_count`

`files.line_count(path)`

Number of lines in a file, counted the way Neovim counts them (by "\n", so a CRLF file counts once per line). Never loads the file whole, so even a file too big to preview is counted.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `integer?`: lines
- Returns `nil`: when the file cannot be read

Defined at line 75.

### `read_lines`

`files.read_lines(path, first, last, max_len)`

Lines first..last (1-based, inclusive) of a file, without reading the lines before them from the top: seeks to the nearest recorded offset first. A trailing "\r" (CRLF) is removed; lines longer than max_len are cut and end in "...".

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |
| `first` | `integer` |  |
| `last` | `integer` |  |
| `max_len?` | `integer` |  |

- Returns `string[]?`: lines
- Returns `nil`: when the file cannot be read

Defined at line 88.

## Internal functions

### `scan`

`scan(path)`

Reads a file once in 1 MB chunks: counts its lines and records the offsets. Cached by path, size and mtime.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `utils.files.Scan?`

Defined at line 23.

## Types

### `utils.files`

Defined at line 5.

### `utils.files.Scan`

| Field | Type | Description |
| --- | --- | --- |
| `size` | `integer` |  |
| `mtime` | `integer` |  |
| `lines` | `integer` |  |
| `offsets` | `table<integer, integer>` | offsets[k] = byte offset (0-based) of line k \* STEP + 1 |

Defined at line 16.
