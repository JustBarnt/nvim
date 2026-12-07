# `utils.dap`

Debugger setup: signs, the stopped-line highlight, step keys that exist only while a session runs, and the adapters and launch configs per language (C, C++ and PHP here). C# is easy-dotnet's own (lua/plugins/lsp/easy-dotnet.lua).

Source: `lua/utils/dap.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `on_session`

`dap.on_session(_, new)`

nvim-dap's on_session listener. It also fires when focus moves between sessions, and `new` is nil only once the last session has ended, so the keys stay while any session runs.

| Parameter | Type | Description |
| --- | --- | --- |
| `_` | `dap.Session?` |  |
| `new` | `dap.Session?` |  |

Defined at line 23.

### `show`

`dap.show(view)`

Opens nvim-dap-view on one of its views. jump_to_view only works while the panel is open, and open() rebuilds the panel, so it opens only when no window in this tab shows it.

| Parameter | Type | Description |
| --- | --- | --- |
| `view` | `dapview.Section` |  |

Defined at line 42.

### `conditional_breakpoint`

`dap.conditional_breakpoint()`

Asks for a condition, then sets a conditional breakpoint on the cursor line. An empty answer sets nothing.

Defined at line 54.

### `codelldb_adapter`

`dap.codelldb_adapter()`

Mason's codelldb, started as a server on a free port. The executable itself, not Mason's codelldb.cmd shim, so no cmd.exe sits between nvim-dap and the adapter. rustaceanvim finds the same install for Rust.

- Returns `dap.ServerAdapter`

Defined at line 65.

### `cmake_targets`

`dap.cmake_targets(dir)`

The executables of every configure preset's build of the project around `dir`, from CMake's file API replies (lua/utils/cmake.lua). A preset not configured since the query was written has no reply and adds nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `utils.dap.Target[]`: targets
- Returns `string?`: root

Defined at line 86.

### `target_label`

`dap.target_label(target)`

"app (x64-debug)", with the configuration when the build has several: "app (vs, Debug)".

| Parameter | Type | Description |
| --- | --- | --- |
| `target` | `utils.dap.Target` |  |

- Returns `string`

Defined at line 106.

### `cmake_program`

`dap.cmake_program()`

The CMake target config's `program`: pick a target, build it in an overseer task, then hand nvim-dap its path. Runs as a coroutine that resumes nvim-dap's, the async form nvim-dap documents for config functions; dap.ABORT cancels the launch. nvim-dap keeps the resolved path, so a restart (\<leader>dr) reuses it without building.

- Returns `thread`

Defined at line 115.

### `cpp_configurations`

`dap.cpp_configurations()`

Launch configs for C and C++, both under codelldb.

- Returns `dap.Configuration[]`

Defined at line 157.

### `php_ini_args`

`dap.php_ini_args()`

`-c <php-debug.ini>` when a php-debug.ini sits next to the php on PATH, else nothing. At work, the ionCube Loader in php.ini crashes PHP once Xdebug's debugger is on, and the project needs ionCube, so debug runs use a copy of php.ini without it (Brent keeps the two in step).

- Returns `string[]`

Defined at line 183.

### `php_adapter`

`dap.php_adapter()`

Mason's php-debug-adapter (vscode-php-debug), run with node directly rather than through Mason's .cmd shim.

- Returns `dap.ExecutableAdapter`

Defined at line 191.

### `serve_port`

`dap.serve_port()`

"Serve and listen"'s port: starts the cake server task (lua/utils/overseer.lua) unless it already runs. nvim-dap calls a config's function fields when the config is used, so this runs on each start, not when the config is defined.

- Returns `integer`

Defined at line 212.

### `php_configurations`

`dap.php_configurations()`

PHP configs. The cake server task turns the debugger on for every request it serves; a server started another way needs that from its own php.ini or flags.

- Returns `dap.Configuration[]`

Defined at line 235.

### `setup`

`dap.setup()`

Adapters and configurations for C, C++ and PHP, the signs and the stopped-line highlight, and the session listener for the step keys. Run from nvim-dap's config (lua/plugins/dap/nvim-dap.lua).

Defined at line 262.

## Internal functions

### `executable_path`

`executable_path()`

Asks for an executable, as main's only config did.

- Returns `string|dap.Abort`

Defined at line 150.

## Settings and values

### `session_keys`

On the arrows while a session runs; with no session the arrows move the cursor again.

Defined at line 10.

### `xdebug_port`

Xdebug connects here: xdebug.client_port in php.ini must match.

Default: `9003`

Defined at line 177.

## Types

### `utils.dap`

Defined at line 6.

### `utils.dap.Target`

| Field | Type | Description |
| --- | --- | --- |
| `preset` | `string` | configure preset whose build folder makes it |

Defined at line 81.
