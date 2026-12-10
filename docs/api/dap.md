# `utils.dap`

Debugger setup: signs, the stopped-line highlight, K as the debugger's hover while it is stopped, the breakpoint margin click, and the adapters and launch configs per language (C, C++ and PHP here). C# is easy-dotnet's own (lua/plugins/lsp/easy-dotnet.lua).

Source: `lua/utils/dap.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `hover`

`dap.hover()`

nvim-dap-view's hover: the value of the word under the cursor, or of the selection in visual mode.

Defined at line 13.

### `hover_or`

`dap.hover_or(fallback)`

`fallback` wrapped to show the debugger's hover instead while a thread is stopped. For the LSP's K, which is buffer-local and so wins over the global K mapped while stopped.

| Parameter | Type | Description |
| --- | --- | --- |
| `fallback` | `function` |  |

- Returns `function`

Defined at line 21.

### `set_stopped`

`dap.set_stopped(on)`

Sets M.stopped, and maps K to the debugger's hover while it holds (for buffers without an LSP), or removes it.

| Parameter | Type | Description |
| --- | --- | --- |
| `on` | `boolean` |  |

Defined at line 32.

### `any_stopped`

`dap.any_stopped(sessions)`

Whether any of the sessions, or their child sessions, has a stopped thread: the only time values can be read.

| Parameter | Type | Description |
| --- | --- | --- |
| `sessions` | `table<integer, dap.Session>` |  |

- Returns `boolean`

Defined at line 47.

### `update_stopped`

`dap.update_stopped()`

Updates M.stopped (and K) from the sessions. Keyed to a stopped thread, not to an open session: PHP's "Listen for Xdebug" session stays open between requests, with nothing to read. nvim-dap sets stopped_thread_id on a stop and clears it on continue, a step, or event_continued; the listeners in M.setup call this after each.

Defined at line 59.

### `on_session`

`dap.on_session(_, _new)`

nvim-dap's on_session listener, which also fires when the last session ends.

| Parameter | Type | Description |
| --- | --- | --- |
| `_` | `dap.Session?` |  |
| `_new` | `dap.Session?` |  |

Defined at line 66.

### `in_margin`

`dap.in_margin(pos)`

Whether a mouse click landed in the status column left of the line number, Visual Studio's breakpoint margin. Found from the column as drawn for the clicked line, so the number's padding counts and the layout (Snacks' statuscolumn) isn't copied here. Lines without a number (wrapped, virtual) have no margin.

| Parameter | Type | Description |
| --- | --- | --- |
| `pos` | `vim.fn.getmousepos.ret` |  |

- Returns `boolean`

Defined at line 75.

### `toggle_breakpoint_at`

`dap.toggle_breakpoint_at(win, line)`

Toggles a breakpoint on `line` of `win` without moving its cursor, as a margin click does in Visual Studio.

| Parameter | Type | Description |
| --- | --- | --- |
| `win` | `integer` |  |
| `line` | `integer` |  |

Defined at line 92.

### `column_click`

`dap.column_click(_minwid, _clicks, button)`

Snacks' status column click function, replaced (M.install_column_click). Left of the number toggles a breakpoint on that line; elsewhere in the column the click only moves to the line, where Snacks' also toggled a fold. Other buttons do nothing. Neovim has already moved the cursor to the clicked line when this runs, so a margin click moves it too (Visual Studio's doesn't). Scheduled, so nvim-dap loads outside the click's evaluation.

| Parameter | Type | Description |
| --- | --- | --- |
| `_minwid` | `integer` |  |
| `_clicks` | `integer` |  |
| `button` | `string` | "l", "r", "m" |

Defined at line 108.

### `install_column_click`

`dap.install_column_click()`

Makes a status column click run M.column_click. Snacks' column draws `%@v:lua.require'snacks.statuscolumn' .click_fold@` around itself, and Neovim calls that on the press whatever \<LeftMouse> is mapped to, so the function itself is replaced: click_fold is Snacks' module field, not a documented API, so a Snacks update can rename it (then clicks toggle folds again). Snacks has no option for its click.

Defined at line 131.

### `show`

`dap.show(view)`

Opens nvim-dap-view on one of its views. jump_to_view only works while the panel is open, and open() rebuilds the panel, so it opens only when no window in this tab shows it.

| Parameter | Type | Description |
| --- | --- | --- |
| `view` | `dapview.Section` |  |

Defined at line 138.

### `input_omnifunc`

`dap.input_omnifunc(findstart, base)`

Omnifunc for M.inline_input's buffer: hands the input's `customlist` completion what the command line would. Like the command line, the word completed starts after the last blank, and the matches replace that word.

| Parameter | Type | Description |
| --- | --- | --- |
| `findstart` | `integer` |  |
| `base` | `string` |  |

- Returns `integer|string[]`

Defined at line 157.

### `inline_input`

`dap.inline_input(opts, on_confirm)`

vim.ui.input in place: a one-line buffer over the cursor line, the prompt shown before the text. Enter confirms, Esc in normal mode, \<C-c> or leaving the window cancels. A buffer rather than a prompt, so motions, text objects and undo work as in any buffer, as they did in nvim-dap-ui's watches.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `{ prompt?: string, default?: string, completion?: string }` |  |
| `on_confirm` | `fun(input: string?)` |  |

Defined at line 178.

### `wrap_input`

`dap.wrap_input()`

Routes vim.ui.input to M.inline_input while an nvim-dap-view window is current (adding, editing and setting watches, setting a variable, the threads filter); everywhere else the input already in place (Snacks.input) answers. vim.ui.input is Neovim's hook for replacing prompts, and dap-view has no option of its own for this.

Defined at line 240.

### `conditional_breakpoint`

`dap.conditional_breakpoint()`

Asks for a condition, then sets a conditional breakpoint on the cursor line. An empty answer sets nothing.

Defined at line 252.

### `codelldb_adapter`

`dap.codelldb_adapter()`

Mason's codelldb, started as a server on a free port. The executable itself, not Mason's codelldb.cmd shim, so no cmd.exe sits between nvim-dap and the adapter. rustaceanvim finds the same install for Rust.

- Returns `dap.ServerAdapter`

Defined at line 263.

### `cmake_targets`

`dap.cmake_targets(dir)`

The executables of every configure preset's build of the project around `dir`, from CMake's file API replies (lua/utils/cmake.lua). A preset not configured since the query was written has no reply and adds nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `utils.dap.Target[]`: targets
- Returns `string?`: root

Defined at line 284.

### `target_label`

`dap.target_label(target)`

"app (x64-debug)", with the configuration when the build has several: "app (vs, Debug)".

| Parameter | Type | Description |
| --- | --- | --- |
| `target` | `utils.dap.Target` |  |

- Returns `string`

Defined at line 304.

### `cmake_program`

`dap.cmake_program()`

The CMake target config's `program`: pick a target, build it in an overseer task, then hand nvim-dap its path. Runs as a coroutine that resumes nvim-dap's, the async form nvim-dap documents for config functions; dap.ABORT cancels the launch. nvim-dap keeps the resolved path, so a restart (Ctrl+Shift+F5) reuses it without building.

- Returns `thread`

Defined at line 313.

### `cpp_configurations`

`dap.cpp_configurations()`

Launch configs for C and C++, both under codelldb.

- Returns `dap.Configuration[]`

Defined at line 355.

### `php_ini_args`

`dap.php_ini_args()`

`-c <php-debug.ini>` when a php-debug.ini sits next to the php on PATH, else nothing. At work, the ionCube Loader in php.ini crashes PHP once Xdebug's debugger is on, and the project needs ionCube, so debug runs use a copy of php.ini without it (Brent keeps the two in step).

- Returns `string[]`

Defined at line 381.

### `php_adapter`

`dap.php_adapter()`

Mason's php-debug-adapter (vscode-php-debug), run with node directly rather than through Mason's .cmd shim.

- Returns `dap.ExecutableAdapter`

Defined at line 389.

### `php_configurations`

`dap.php_configurations()`

PHP configs. For the CakePHP app, start the server with cake.bat and the debug lines in its ini, then listen: each request connects. "Serve and listen", which ran `php -S` itself without the cake shell in front, is gone: watches raised PHP errors on the next page there, and never did with cake.bat.

- Returns `dap.Configuration[]`

Defined at line 411.

### `setup`

`dap.setup()`

Adapters and configurations for C, C++ and PHP, the signs and the stopped-line highlight, and the listeners that keep M.stopped. Run from nvim-dap's config (lua/plugins/dap/nvim-dap.lua). nvim-dap-view opens and closes itself with a session (its auto_toggle).

Defined at line 438.

## Internal functions

### `executable_path`

`executable_path()`

Asks for an executable, as main's only config did.

- Returns `string|dap.Abort`

Defined at line 348.

## Settings and values

### `stopped`

Whether a thread is stopped, kept by M.update_stopped. K shows the debugger's hover only then.

Default: `false`

Defined at line 10.

### `xdebug_port`

Xdebug connects here: xdebug.client_port in php.ini must match.

Default: `9003`

Defined at line 375.

## Types

### `utils.dap`

Defined at line 7.

### `utils.dap.Target`

| Field | Type | Description |
| --- | --- | --- |
| `preset` | `string` | configure preset whose build folder makes it |

Defined at line 279.
