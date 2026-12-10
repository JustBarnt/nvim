# `utils.lsp`

LSP helpers: what each server was started with, the :LspInfo report built from it, the tools mason installs, and the client capabilities every server gets.

Source: `lua/utils/lsp.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `record`

`lsp.record(name, root, cmd, env)`

Records the command and environment a server's `cmd` function starts, for :LspInfo.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` | client name, as in vim.lsp.config |
| `root?` | `string` | the client's root_dir |
| `cmd` | `string[]` |  |
| `env?` | `table<string, string>` |  |

Defined at line 29.

### `started_by`

`lsp.started_by(client)`

The command and environment a client was started with: its table cmd, else what its cmd function recorded.

| Parameter | Type | Description |
| --- | --- | --- |
| `client` | `vim.lsp.Client` |  |

- Returns `utils.lsp.Started?`

Defined at line 36.

### `shim_target`

`lsp.shim_target(path)`

The .exe a Windows .cmd shim runs, such as mason's bin/clangd.CMD: "%dp0%\..\packages\clangd\clangd_23.1.0\bin\clangd.exe" %\*, where %dp0% is the shim's own folder.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string?`

Defined at line 51.

### `info_lines`

`lsp.info_lines(all)`

The :LspInfo report, as markdown lines.

| Parameter | Type | Description |
| --- | --- | --- |
| `all` | `boolean` | every client, not only the current buffer's |

- Returns `string[]`

Defined at line 86.

### `info`

`lsp.info(all)`

Shows the :LspInfo report in a float. `q` or \<Esc> closes it.

| Parameter | Type | Description |
| --- | --- | --- |
| `all` | `boolean` |  |

Defined at line 159.

### `restart`

`lsp.restart(name)`

:LspRestart [name]: stops the current buffer's LSP clients (only `name` when given), waits until they have exited, then starts them again in every buffer they served, through vim.lsp.enable's FileType autocmd (group nvim.lsp.enable, which vim.lsp.enable fires itself with :doautoall). A fresh start with the config read again: `:lsp restart clangd` kept a missing header's error after the header was built (2026-12-07), and `:lsp stop clangd | edit` can't be typed, since :lsp takes `|` as a client name.

| Parameter | Type | Description |
| --- | --- | --- |
| `name?` | `string` | client name; nil or "" for every client of the buffer |

- Returns `integer`: restarted the number of clients stopped

Defined at line 198.

### `wants_install`

`lsp.wants_install(tool, installed, on_path)`

Whether mason should install a tool. A tool with `only_if_missing` is installed only when no such executable is on PATH, so a system install (LLVM's or Visual Studio's clangd) wins when present.

| Parameter | Type | Description |
| --- | --- | --- |
| `tool` | `user.Tool` |  |
| `installed` | `boolean` | the mason package is already installed |
| `on_path` | `boolean` | the `only_if_missing` executable is on PATH |

- Returns `boolean`

Defined at line 252.

### `capabilities`

`lsp.capabilities()`

Client capabilities for every server: Neovim's (folding ranges included), multiline semantic tokens, snippets, and blink.cmp's completion support.

- Returns `lsp.ClientCapabilities`

Defined at line 262.

### `enable_features`

`lsp.enable_features(client, buf)`

Turns on what each server supports, for one buffer.

| Parameter | Type | Description |
| --- | --- | --- |
| `client` | `vim.lsp.Client` |  |
| `buf` | `integer` |  |

Defined at line 277.

### `set_keymaps`

`lsp.set_keymaps(buf, client_name)`

LSP keys for one buffer. Goto and symbol keys open snacks pickers; gra opens tiny-code-action.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `client_name` | `string` |  |

Defined at line 299.

## Internal functions

### `started_key`

`started_key(name, root)`

Key for M.started: the same server runs once per root, so the name alone would mix up their commands. \0 can't occur in a name or a path, so no name and root pair collides with another.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |
| `root?` | `string` |  |

Defined at line 20.

### `server_text`

`server_text(server)`

"clangd version 23.1.0" rather than "clangd clangd version 23.1.0": clangd's version already names it.

| Parameter | Type | Description |
| --- | --- | --- |
| `server?` | `lsp.ServerInfo` |  |

- Returns `string`

Defined at line 73.

## Settings and values

### `started`

What a server's `cmd` function started, keyed by name and root. Neovim keeps only the function in client.config.cmd, so without this nothing can show which executable and environment a client runs with.

Default: `{}`

Defined at line 14.

## Types

### `utils.lsp`

Defined at line 5.

### `utils.lsp.Started`

| Field | Type | Description |
| --- | --- | --- |
| `cmd` | `string[]` |  |
| `env?` | `table<string, string>` |  |

Defined at line 10.
