# `utils.cmake`

CMake presets and build folders, read from the files instead of parsing `cmake --list-presets` text. Shared by utils/clangd.lua (where a build folder is), utils/overseer.lua (which presets to offer) and utils/dap.lua (which executables a build makes, from CMake's file API).

Source: `lua/utils/cmake.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `root`

`cmake.root(dir)`

The nearest folder at or above `dir` with a presets file.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string?`

Defined at line 28.

### `presets`

`cmake.presets(root, kind)`

All presets of one kind ("configurePresets", "buildPresets", ...), hidden ones included because others inherit from them. CMakeUserPresets.json comes first and wins a name both files use.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `kind` | `string` |  |

- Returns `table<string, table>`: by_name
- Returns `string[]`: order names in file order

Defined at line 37.

### `resolve`

`cmake.resolve(by_name, name, field)`

A preset's field, from the preset itself or else the first parent in `inherits` that has it.

| Parameter | Type | Description |
| --- | --- | --- |
| `by_name` | `table<string, table>` |  |
| `name` | `string` |  |
| `field` | `string` |  |

- Returns `any`

Defined at line 83.

### `cache_var`

`cmake.cache_var(by_name, name, var)`

A cache variable's value. CMake allows both `"VAR": "value"` and `"VAR": { "type": ..., "value": ... }`.

| Parameter | Type | Description |
| --- | --- | --- |
| `by_name` | `table<string, table>` |  |
| `name` | `string` |  |
| `var` | `string` |  |

- Returns `string?`

Defined at line 94.

### `msvc_arch`

`cmake.msvc_arch(root, configure_preset)`

The target architecture when a configure preset must run inside vcvarsall.bat's environment, else nil. Either its `architecture` or `toolset` has "strategy": "external" (CMake's way of saying the environment is set up outside CMake, as Visual Studio's presets do; Waku's presets use this), or its compiler is cl or clang-cl.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `configure_preset` | `string` |  |

- Returns `string?`

Defined at line 110.

### `build_configure_preset`

`cmake.build_configure_preset(root, build_preset)`

The configure preset a build preset builds.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `build_preset` | `string` |  |

- Returns `string?`

Defined at line 136.

### `names`

`cmake.names(root, kind)`

Names of the presets of one kind that can be run: hidden ones left out.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `kind` | `string` |  |

- Returns `string[]`

Defined at line 144.

### `binary_dir`

`cmake.binary_dir(root, name, by_name)`

A configure preset's build folder: the first binaryDir along its `inherits` chain, macros expanded.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `name` | `string` | configure preset |
| `by_name?` | `table<string, table>` | configure presets, when the caller already read them |

- Returns `string?`

Defined at line 181.

### `query_codemodel`

`cmake.query_codemodel(build_dir)`

Asks for the codemodel reply. The query must exist before CMake configures, so the configure tasks call this.

| Parameter | Type | Description |
| --- | --- | --- |
| `build_dir` | `string` |  |

Defined at line 192.

### `executables`

`cmake.executables(build_dir)`

The executable targets in the newest file API reply of `build_dir`. nil when there is no reply: the folder was never configured, or not since the query was written.

| Parameter | Type | Description |
| --- | --- | --- |
| `build_dir` | `string` |  |

- Returns `utils.cmake.Executable[]?`

Defined at line 214.

## Internal functions

### `read_json`

`read_json(path)`

A JSON file's content, or nil when it is missing or invalid: a broken presets file means no presets, not an error on every lookup.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `any?`

Defined at line 14.

### `walk`

`walk(by_name, name, get, seen)`

The first non-nil `get(preset)` along a preset's `inherits` chain, depth first, as CMake resolves fields: the preset itself, then each parent in order. `seen` stops a cycle in a broken file.

| Parameter | Type | Description |
| --- | --- | --- |
| `by_name` | `table<string, table>` |  |
| `name` | `string` |  |
| `get` | `fun(preset: table): any` |  |
| `seen?` | `table<string, boolean>` |  |

- Returns `any`

Defined at line 58.

### `expand`

`expand(dir, root, preset_name)`

Expands the CMake preset macros a binaryDir uses. ${presetName} is the preset being configured, even when the binaryDir comes from a parent.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |
| `root` | `string` |  |
| `preset_name` | `string` |  |

- Returns `string`

Defined at line 157.

## Settings and values

### `debug_configs`

Multi-config builds (Visual Studio, Ninja Multi-Config) report every configuration: these are the ones to debug.

Default: `{ "Debug", "RelWithDebInfo" }`

Defined at line 202.

## Types

### `utils.cmake`

Defined at line 6.

### `utils.cmake.Executable`

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` | target name |
| `path` | `string` | the executable, absolute |
| `config` | `string` | configuration name; "" in a single-config build without CMAKE_BUILD_TYPE |
| `multi_config` | `boolean` | the build has several configurations, so building needs --config |

Defined at line 209.
