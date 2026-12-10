# `utils.exe`

Executable lookups remembered across sessions, for checks that run at every start. On Windows vim.fn.executable searches every PATH folder for every PATHEXT extension and caches nothing: 14-26 ms a call with Brent's 72 PATH folders, the most for a tool that isn't installed.

Source: `lua/utils/exe.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `path`

`exe.path(name)`

The full path of `name` on PATH, or nil. A path found before is trusted while the file is still there (one stat); "not installed" for missing_ttl while PATH is unchanged. Anything else is looked up again.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `string?`

Defined at line 54.

### `has`

`exe.has(name)`

Whether `name` is on PATH, through M.path.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |

- Returns `boolean`

Defined at line 75.

### `reset`

`exe.reset()`

Forgets what was loaded, so the next lookup reads M.file again. For tests.

Defined at line 80.

## Internal functions

### `load`

`load()`

The remembered lookups, read from M.file once per session; empty when it's missing or unreadable.

- Returns `table<string, utils.exe.Entry>`

Defined at line 26.

### `save`

`save()`

Writes the lookups to M.file, once per batch of lookups, on the next loop turn.

Defined at line 38.

## Settings and values

### `file`

Where the lookups are kept. Tests point it elsewhere.

Default: `vim.fs.joinpath(vim.fn.stdpath("cache"), "executables.json")`

Defined at line 9.

### `missing_ttl`

How long "not installed" is believed while PATH stays the same: a tool installed into a folder already on PATH changes nothing a cheaper check could see.

Default: `24 * 60 * 60`

Defined at line 13.

## Types

### `utils.exe`

Defined at line 6.

### `utils.exe.Entry`

| Field | Type | Description |
| --- | --- | --- |
| `path` | `string\|false` | the full path, false when not found |
| `at` | `integer` | os.time() of the lookup |
| `path_key` | `string` | sha256 of PATH at the lookup |

Defined at line 19.
