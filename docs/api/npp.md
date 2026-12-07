# `utils.npp`

Notepad++ line numbers for log files. Support techs read customers' logs in Notepad++ and pass on its line numbers. Notepad++ ends a line at every CRLF, LF or lone CR; Neovim reads a file with one line ending, so a lone CR inside a line (the flagship application writes them into its logs) is a character to it, and every one puts Neovim's line numbers one behind. This maps between the two without changing the buffer: the statusline shows the cursor's Notepad++ line, and :NppLine {n} jumps to one.

Logs run to several GB, so the lone CRs are found by rg in the file on disk, in the background, once per read: a sorted list of the lines that hold one. Neovim never scans the text.

Source: `lua/utils/npp.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `build`

`npp.build(buf, on_done)`

Builds the index of a buffer from its file, in the background; `on_done` runs on the main loop when it's ready.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `on_done?` | `fun(index: utils.npp.Index)` |  |

Defined at line 27.

### `ready`

`npp.ready(buf)`

The buffer's index when it's ready and the buffer still matches the file it came from. 'modified' says that, not b:changedtick: plugins bump the tick after a read without changing the text. A :w rebuilds the index (setup).

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `utils.npp.Index?`

Defined at line 77.

### `npp_line`

`npp.npp_line(buf, lnum, col)`

The Notepad++ line of a buffer position (1-based line, 0-based byte column), or nil while there's no ready index.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `lnum` | `integer` |  |
| `col` | `integer` |  |

- Returns `integer?`

Defined at line 129.

### `position`

`npp.position(buf, n)`

Where Notepad++ line `n` starts in the buffer: (1-based line, 0-based byte column), or nil without a ready index. Line l starts Notepad++ line l + before(l), which grows with l, so the line is found by a binary search; the rest is how many lone CRs into that line Notepad++ line `n` begins.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `n` | `integer` |  |

- Returns `integer?`: , integer?

Defined at line 149.

### `command`

`npp.command(arg)`

:NppLine {n}: jumps to Notepad++ line n (in the jumplist, so \<C-o> comes back); without n, shows the cursor's.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` |  |

Defined at line 175.

### `status`

`npp.status()`

The statusline item: the cursor's Notepad++ line, only in a buffer whose lines differ from Notepad++'s.

- Returns `string?`

Defined at line 213.

### `keymaps`

`npp.keymaps(buf)`

Keys for jumping to a Notepad++ line, in a log's buffer only: `{count}gL` as `{count}G` is for Neovim's lines (no count: show the cursor's), and \<leader>j asking for the number.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 232.

### `setup`

`npp.setup()`

Indexes each .log file on read (and again on write) and maps its keys, forgets a wiped buffer's index, and defines :NppLine. Only .log files: they are what support reads in Notepad++.

Defined at line 247.

## Internal functions

### `before`

`before(index, lnum)`

How many lone CRs lie on lines before `lnum`: the first position in the sorted list at or after it.

| Parameter | Type | Description |
| --- | --- | --- |
| `index` | `utils.npp.Index` |  |
| `lnum` | `integer` |  |

- Returns `integer`

Defined at line 88.

### `lone_cols`

`lone_cols(buf, lnum)`

0-based byte columns of the lone CRs in a buffer line. With 'fileformat' unix (a file with some LF-only lines), a CRLF leaves its CR at the end of the line: that one ends the line in Notepad++ too, so it isn't lone.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `lnum` | `integer` |  |

- Returns `integer[]`

Defined at line 106.

## Settings and values

### `indexes`

Default: `{}`

Defined at line 18.

### `rg_args`

rg's arguments: a CR not followed by LF (a lookahead, so PCRE2), one output line "\<line>:" per match. --text because logs can hold binary bytes (raw TCP data), which would otherwise stop rg at the first one.

Defined at line 22.

## Types

### `utils.npp`

Defined at line 11.

### `utils.npp.Index`

| Field | Type | Description |
| --- | --- | --- |
| `state` | `"building"\|"ready"\|"failed"` |  |
| `lines` | `integer[]` | Neovim line of each lone CR, one entry per CR, sorted |

Defined at line 16.
