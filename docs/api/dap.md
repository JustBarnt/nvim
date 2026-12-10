# `utils.dap`

Debugger setup: signs, the stopped-line highlight, step keys that exist only while the debugger is stopped, and the adapters and launch configs per language (C, C++ and PHP here). C# is easy-dotnet's own (lua/plugins/lsp/easy-dotnet.lua).

Source: `lua/utils/dap.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `set_step_keys`

`dap.set_step_keys(on)`

Maps the step keys, or removes them.

| Parameter | Type | Description |
| --- | --- | --- |
| `on` | `boolean` |  |

Defined at line 21.

### `any_stopped`

`dap.any_stopped(sessions)`

Whether any of the sessions, or their child sessions, has a stopped thread: the only time stepping works.

| Parameter | Type | Description |
| --- | --- | --- |
| `sessions` | `table<integer, dap.Session>` |  |

- Returns `boolean`

Defined at line 40.

### `update_step_keys`

`dap.update_step_keys()`

Maps the step keys while a thread is stopped and removes them otherwise. Keyed to a session being open, they outlived the stop: PHP's "Listen for Xdebug" session stays open between requests, and a step with nothing stopped failed. nvim-dap sets stopped_thread_id on a stop and clears it on continue, a step, or event_continued; the listeners in M.setup call this after each.

Defined at line 53.

### `on_session`

`dap.on_session(_, _new)`

nvim-dap's on_session listener, which also fires when the last session ends.

| Parameter | Type | Description |
| --- | --- | --- |
| `_` | `dap.Session?` |  |
| `_new` | `dap.Session?` |  |

Defined at line 60.

### `show`

`dap.show(view)`

Opens nvim-dap-view on one of its views. jump_to_view only works while the panel is open, and open() rebuilds the panel, so it opens only when no window in this tab shows it.

| Parameter | Type | Description |
| --- | --- | --- |
| `view` | `dapview.Section` |  |

Defined at line 67.

### `input_omnifunc`

`dap.input_omnifunc(findstart, base)`

Omnifunc for M.inline_input's buffer: hands the input's `customlist` completion what the command line would. Like the command line, the word completed starts after the last blank, and the matches replace that word.

| Parameter | Type | Description |
| --- | --- | --- |
| `findstart` | `integer` |  |
| `base` | `string` |  |

- Returns `integer|string[]`

Defined at line 86.

### `inline_input`

`dap.inline_input(opts, on_confirm)`

vim.ui.input in place: a one-line buffer over the cursor line, the prompt shown before the text. Enter confirms, Esc in normal mode, \<C-c> or leaving the window cancels. A buffer rather than a prompt, so motions, text objects and undo work as in any buffer, as they did in nvim-dap-ui's watches.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `{ prompt?: string, default?: string, completion?: string }` |  |
| `on_confirm` | `fun(input: string?)` |  |

Defined at line 107.

### `wrap_input`

`dap.wrap_input()`

Routes vim.ui.input to M.inline_input while an nvim-dap-view window is current (adding, editing and setting watches, setting a variable, the threads filter); everywhere else the input already in place (Snacks.input) answers. vim.ui.input is Neovim's hook for replacing prompts, and dap-view has no option of its own for this.

Defined at line 169.

### `conditional_breakpoint`

`dap.conditional_breakpoint()`

Asks for a condition, then sets a conditional breakpoint on the cursor line. An empty answer sets nothing.

Defined at line 181.

### `codelldb_adapter`

`dap.codelldb_adapter()`

Mason's codelldb, started as a server on a free port. The executable itself, not Mason's codelldb.cmd shim, so no cmd.exe sits between nvim-dap and the adapter. rustaceanvim finds the same install for Rust.

- Returns `dap.ServerAdapter`

Defined at line 192.

### `cmake_targets`

`dap.cmake_targets(dir)`

The executables of every configure preset's build of the project around `dir`, from CMake's file API replies (lua/utils/cmake.lua). A preset not configured since the query was written has no reply and adds nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `utils.dap.Target[]`: targets
- Returns `string?`: root

Defined at line 213.

### `target_label`

`dap.target_label(target)`

"app (x64-debug)", with the configuration when the build has several: "app (vs, Debug)".

| Parameter | Type | Description |
| --- | --- | --- |
| `target` | `utils.dap.Target` |  |

- Returns `string`

Defined at line 233.

### `cmake_program`

`dap.cmake_program()`

The CMake target config's `program`: pick a target, build it in an overseer task, then hand nvim-dap its path. Runs as a coroutine that resumes nvim-dap's, the async form nvim-dap documents for config functions; dap.ABORT cancels the launch. nvim-dap keeps the resolved path, so a restart (\<leader>dr) reuses it without building.

- Returns `thread`

Defined at line 242.

### `cpp_configurations`

`dap.cpp_configurations()`

Launch configs for C and C++, both under codelldb.

- Returns `dap.Configuration[]`

Defined at line 284.

### `php_ini_args`

`dap.php_ini_args()`

`-c <php-debug.ini>` when a php-debug.ini sits next to the php on PATH, else nothing. At work, the ionCube Loader in php.ini crashes PHP once Xdebug's debugger is on, and the project needs ionCube, so debug runs use a copy of php.ini without it (Brent keeps the two in step).

- Returns `string[]`

Defined at line 310.

### `php_adapter`

`dap.php_adapter()`

Mason's php-debug-adapter (vscode-php-debug), run with node directly rather than through Mason's .cmd shim.

- Returns `dap.ExecutableAdapter`

Defined at line 318.

### `php_configurations`

`dap.php_configurations()`

PHP configs. For the CakePHP app, start the server with cake.bat and the debug lines in its ini, then listen: each request connects. "Serve and listen", which ran `php -S` itself without the cake shell in front, is gone: watches raised PHP errors on the next page there, and never did with cake.bat.

- Returns `dap.Configuration[]`

Defined at line 340.

### `setup`

`dap.setup()`

Adapters and configurations for C, C++ and PHP, the signs and the stopped-line highlight, and the listeners for the step keys. Run from nvim-dap's config (lua/plugins/dap/nvim-dap.lua). nvim-dap-view opens and closes itself with a session (its auto_toggle).

Defined at line 367.

## Internal functions

### `executable_path`

`executable_path()`

Asks for an executable, as main's only config did.

- Returns `string|dap.Abort`

Defined at line 277.

## Settings and values

### `session_keys`

On the arrows while a thread is stopped; otherwise the arrows move the cursor.

Defined at line 10.

### `xdebug_port`

Xdebug connects here: xdebug.client_port in php.ini must match.

Default: `9003`

Defined at line 304.

## Types

### `utils.dap`

Defined at line 6.

### `utils.dap.Target`

| Field | Type | Description |
| --- | --- | --- |
| `preset` | `string` | configure preset whose build folder makes it |

Defined at line 208.
