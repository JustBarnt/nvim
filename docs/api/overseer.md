# `utils.overseer`

Overseer templates for what overseer cannot discover itself. Node scripts, cargo, just, make and the like come from overseer's own providers; dotnet from easy-dotnet.

Source: `lua/utils/overseer.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `cmake_cmd`

`overseer.cmake_cmd(root, configure_preset, cmd)`

The command for a preset, run inside vcvarsall.bat's environment when its configure preset needs MSVC. Without that, CMake picks whatever compiler is first on PATH (MinGW's on Brent's machines), and Waku's CMakeLists stops.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `configure_preset` | `string?` |  |
| `cmd` | `string[]` |  |

- Returns `string[]`

Defined at line 15.

### `cmake_tasks`

`overseer.cmake_tasks(dir)`

One entry per preset, so overseer's picker lists them all and filters as you type. A form with an enum field would only offer the presets through completion, after you start typing.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `overseer.TemplateDefinition[]|string`

Defined at line 62.

### `build_target_task`

`overseer.build_target_task(root, preset, exe)`

A task that builds one target in a configure preset's build folder, for the debugger to launch afterwards. Builds the folder directly: a project may have no build preset for the configure preset.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `preset` | `string` | configure preset |
| `exe` | `utils.cmake.Executable` |  |

- Returns `overseer.TaskDefinition`

Defined at line 108.

### `cake_app`

`overseer.cake_app(dir)`

A CakePHP 2 app under `dir`, one folder down, known by its `Console\cake.bat`, whatever the app folder is called (Brent's is `Application`). Returns the app folder.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string?`

Defined at line 129.

### `cake_server_task`

`overseer.cake_server_task(dir, app)`

CakePHP's built-in server with Xdebug's debugger on, for every request. `cake server` only runs this same command (ServerShell::main), but as a second PHP process under the cake shell: -d flags can't reach it, and with the debugger on through php.ini the shell connects as well. Run directly, it is one process and the flags apply to it alone, so php.ini can keep `xdebug.mode = off` for every other PHP run. With a php-debug.ini next to php, it runs with that instead of php.ini (Utils.dap.php_ini_args).

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` | the project root, where the task runs |
| `app` | `string` |  |

- Returns `overseer.TaskDefinition`

Defined at line 146.

### `cake_tasks`

`overseer.cake_tasks(dir)`

The CakePHP tasks for `dir`'s app. With no app, a string instead: overseer shows it as the provider's message, saying why there are no Cake tasks.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `overseer.TemplateDefinition[]|string`

Defined at line 175.

### `msbuild_tasks`

`overseer.msbuild_tasks(dir)`

MSBuild for the current buffer's solution (vcxproj.solution_for: the one the statusline shows, so a library inside a bigger solution builds the bigger one), else the solutions around `dir`: build, rebuild and clean. Like Visual Studio's Build menu, only for the active configuration: the solution configuration that builds the one :VcxprojDatabase remembered (vcxproj.solution_configuration). Until one is picked, or when the solution has none that builds it, every configuration is listed. Errors go to quickfix like CMake's (GenerateFullPaths, so their paths open from anywhere).

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `overseer.TemplateDefinition[]|string`

Defined at line 198.

### `checkout_tasks`

`overseer.checkout_tasks(dir)`

One entry per local branch, as for CMake presets: the picker lists them all. Branches checked out in a worktree are left out.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `overseer.TemplateDefinition[]|string`

Defined at line 247.

### `setup`

`overseer.setup()`

Registers M.templates with overseer. Run from overseer's config, after overseer.setup.

Defined at line 303.

## Internal functions

### `cmake_task`

`cmake_task(name, root, configure_preset, cmd, configures)`

A ready-to-run template: no params, so overseer runs it without opening its form.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |
| `root` | `string` |  |
| `configure_preset` | `string?` |  |
| `cmd` | `string[]` |  |
| `configures?` | `boolean` | the task configures `configure_preset`'s build folder |

- Returns `overseer.TemplateDefinition`

Defined at line 39.

## Settings and values

### `CAKE_SERVER`

Default: `"cake server (debug)"`

Defined at line 123.

### `templates`

Defined at line 275.

## Types

### `utils.overseer`

Defined at line 7.
