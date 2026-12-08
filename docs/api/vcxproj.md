# `utils.vcxproj`

compile_commands.json for Visual Studio C++ projects (.vcxproj), so clangd works on them. Visual Studio's IntelliSense gets each file's compiler flags from an MSBuild target, GetClCommandLines (Microsoft.Cpp.DesignTime.targets), and MSBuild 17.8+ prints a target's items as JSON with -getItem: the exact command lines, about a second per project, without building. Each command becomes one compile_commands.json entry per source file. Plan and tests behind it: https://claude.ai/artifact/VHqWGa7bcLc2vXrKHQr3EH

Limit, as in Visual Studio: headers a project generates while it builds (custom build steps, MIDL, Qt's moc) exist only after one build; the command says which projects have such steps.

Source: `lua/utils/vcxproj.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `projects`

`vcxproj.projects(path)`

The .vcxproj files of a solution (.sln or .slnx), or the project itself. Absolute, normalized paths, in the order the solution's tree shows them (lua/utils/solution.lua).

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string[]`

Defined at line 49.

### `configurations`

`vcxproj.configurations(projects)`

The Configuration|Platform pairs the projects declare (ProjectConfiguration items), in their order, without repeats.

| Parameter | Type | Description |
| --- | --- | --- |
| `projects` | `string[]` |  |

- Returns `string[]`

Defined at line 66.

### `solution_configurations`

`vcxproj.solution_configurations(path)`

The Configuration|Platform pairs to build a solution with, which MSBuild takes from the solution, not its projects (a solution's Debug|x86 builds the projects' Debug|Win32). From a .sln's SolutionConfigurationPlatforms, a .slnx's BuildType and Platform names, or a .vcxproj's own ProjectConfiguration items.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string[]`

Defined at line 84.

### `solution_configuration`

`vcxproj.solution_configuration(path, project_config)`

The solution configuration that builds a project configuration, the kind :VcxprojDatabase remembers: Visual Studio's C++ solutions call a configuration Debug|x86 when their projects build Debug|Win32, so the names can't just be compared. Found by, in order:

```text
  1. a .sln's ProjectConfigurationPlatforms line `{guid}.Debug|x86.ActiveCfg = Debug|Win32` (the first project
     that maps to it decides), a .slnx's x86 for a project's Win32 (its default mapping; per-project <Platform>
     overrides aren't read), or a .vcxproj's own configuration
  2. a solution configuration of the same name
```

nil when none of the solution's configurations builds it.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` | .sln, .slnx or .vcxproj |
| `project_config` | `string` | Configuration\|Platform |

- Returns `string?`

Defined at line 124.

### `has_configuration`

`vcxproj.has_configuration(project, config)`

Whether a project declares a configuration.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `string` |  |
| `config` | `string` |  |

- Returns `boolean`

Defined at line 162.

### `remembered`

`vcxproj.remembered(solution)`

The configuration remembered for a solution: by its path, else by its file name.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` |  |

- Returns `string?`

Defined at line 200.

### `remember`

`vcxproj.remember(solution, config)`

Remembers the Configuration|Platform picked for a solution, twice: by its path, and by its file name, so a second checkout of the same solution elsewhere (a worktree, home and work) starts from the same choice (Brent's call in the qmlls/vcxproj doc).

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` |  |
| `config` | `string` |  |

Defined at line 210.

### `solution_for`

`vcxproj.solution_for(buf)`

The solution or project a buffer belongs to, for the statusline: the solution of the database its clangd uses, else the first of M.find's candidates that has a remembered configuration, else the only candidate. The upward search runs once per buffer, not per redraw.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `string?`

Defined at line 246.

### `status`

`vcxproj.status(buf)`

The statusline's text for a C or C++ buffer: the Configuration|Platform its solution's database was built with, or nil when there is no solution or no configuration picked yet.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `string?`

Defined at line 272.

### `click`

`vcxproj.click()`

The statusline's click on the configuration: picks another one for the current buffer's solution and rebuilds the database, as :VcxprojDatabase! does. Called by the statusline with (minwid, clicks, button, mods).

Defined at line 279.

### `database_dir`

`vcxproj.database_dir(solution)`

Where a solution's compile_commands.json goes: Neovim's cache folder, one folder per solution path.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` |  |

- Returns `string`

Defined at line 287.

### `compiler`

`vcxproj.compiler(props)`

cl.exe for a project, as Visual Studio runs it: \<VCToolsInstallDir>bin/Hostx64/\<target>/cl.exe. The path names the install and toolset, from which lua/utils/clangd.lua sets up MSVC's environment and picks the matching clangd.

| Parameter | Type | Description |
| --- | --- | --- |
| `props` | `table<string, string>` | MSBuild properties VCToolsInstallDir and PlatformTarget |

- Returns `string`

Defined at line 304.

### `int_dir`

`vcxproj.int_dir(props)`

The project's intermediate folder, absolute and without a trailing slash: MSBuild's IntDir, which is relative to the project's folder (ProjectDir) unless it starts with a drive or `\\`. nil when MSBuild reported none.

| Parameter | Type | Description |
| --- | --- | --- |
| `props` | `table<string, string>` | MSBuild properties IntDir and ProjectDir |

- Returns `string?`

Defined at line 339.

### `convert`

`vcxproj.convert(json)`

Converts MSBuild's -getItem/-getProperty JSON for one project into compile_commands.json entries. IncludePath (Visual Studio's "VC++ Directories": MSVC, the Windows SDK and a project's own additions) isn't on the command line, so it's added, as system headers (/imsvc: no warnings from them). The intermediate folder (M.int_dir) is added as an include folder too: cl.exe's `#import "x.dll"` writes x.tlh and x.tli there, and clang, which can't read a type library, can `#include "x.tlh"` from the last build instead.

| Parameter | Type | Description |
| --- | --- | --- |
| `json` | `table` | decoded MSBuild output: { Properties = {...}, Items = { ClCommandLines = {...}, ... } } |

- Returns `utils.vcxproj.Result`

Defined at line 362.

### `msbuild`

`vcxproj.msbuild()`

MSBuild.exe from the newest Visual Studio (vswhere; cached).

- Returns `string?`

Defined at line 421.

### `msbuild_command`

`vcxproj.msbuild_command(msbuild, project, solution, config)`

The MSBuild command that asks one project of `solution` for its command lines. It sets the Solution\* properties Visual Studio sets when it builds through a solution: MSBuild run on a lone .vcxproj leaves them unset, and a project that imports `$(SolutionDir)...` then finds nothing, since SolutionDir falls back to its own folder.

| Parameter | Type | Description |
| --- | --- | --- |
| `msbuild` | `string` |  |
| `project` | `string` |  |
| `solution` | `string` |  |
| `config` | `string` | Configuration\|Platform |

- Returns `string[]`

Defined at line 450.

### `query`

`vcxproj.query(msbuild, project, solution, config, on_done)`

Asks MSBuild for one project's command lines, in the background.

| Parameter | Type | Description |
| --- | --- | --- |
| `msbuild` | `string` |  |
| `project` | `string` |  |
| `solution` | `string` | the solution the project is built through |
| `config` | `string` | Configuration\|Platform |
| `on_done` | `fun(result?: utils.vcxproj.Result, err?: string)` |  |

Defined at line 486.

### `find`

`vcxproj.find(dir)`

The solutions (.slnx, .sln) in the nearest folder above `dir` that has one, else the .vcxproj files there.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string[]`: candidates in the nearest folder that has any

Defined at line 502.

### `generate`

`vcxproj.generate(solution, config)`

Writes the database for a solution and Configuration|Platform: every project queried at once, entries merged (a file in two projects keeps the first). Hands the folder to clangd for the solution's root.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` |  |
| `config` | `string` |  |

Defined at line 521.

### `finish`

`vcxproj.finish(solution, config, results, notes)`

Once every project's query is back: merges their entries (a file in two projects keeps the first, as clangd takes one command per file), writes compile_commands.json and vcxproj.json (the projects it came from, for M.stale), says what happened, and hands the folder to clangd for the solution's root so it restarts on it at once.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` |  |
| `config` | `string` |  |
| `results` | `utils.vcxproj.Result[]` |  |
| `notes` | `string[]` |  |

Defined at line 570.

### `root`

`vcxproj.root(solution)`

The clangd root a solution's files get: their root marker, as after/lsp/clangd.lua's root_dir finds it, else the solution's folder (that root_dir's fallback).

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` |  |

- Returns `string`

Defined at line 604.

### `stale`

`vcxproj.stale(dir)`

Projects changed since the database in `dir` was written, when it came from this command.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string[]`

Defined at line 615.

### `command`

`vcxproj.command(arg, ask)`

:VcxprojDatabase[!] [solution or project]: the nearest one when none is given. The configuration is asked once per solution and remembered; ! asks again.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` |  |
| `ask` | `boolean` |  |

Defined at line 635.

### `setup`

`vcxproj.setup()`

:VcxprojDatabase and \<leader>cV. Terminal only (init.lua calls it outside VSNeo): Visual Studio has its own IntelliSense, and VSNeo runs no clangd.

Defined at line 681.

## Internal functions

### `key`

`key(path)`

A path as a lookup key: normalized and lower case, because Windows paths ignore case and the same solution reaches here spelled as typed, as found, or as MSBuild prints it.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 26.

### `read`

`read(path)`

A file's text without its byte order mark, nil when it can't be opened. Binary mode: a solution's CRLF line ends reach the line patterns as they are.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string?`

Defined at line 34.

### `read_store`

`read_store()`

The remembered configurations, always with both tables: a missing or damaged file reads as empty, so it costs the remembered choices (asked again), never the command.

- Returns `table`

Defined at line 169.

### `cached_store`

`cached_store()`

The store, read once and kept until M.remember changes it.

- Returns `table`

Defined at line 190.

### `database_solution`

`database_solution(buf)`

The solution whose database a buffer's clangd uses: the database saved for the buffer's clangd root (lua/utils/clangd.lua), and the solution its vcxproj.json names. A library with its own solution inside a solution that builds it shares the outer root, so this is the outer solution, not the nearest one. nil when that database didn't come from this command.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `string?`

Defined at line 227.

### `target_arch`

`target_arch(props)`

A project's target as cl.exe's bin folder names it: x86 (MSBuild's Win32), x64 or arm64. Default x64.

| Parameter | Type | Description |
| --- | --- | --- |
| `props` | `table<string, string>` | MSBuild property PlatformTarget |

- Returns `string`

Defined at line 295.

### `generates_code`

`generates_code(outputs)`

Whether a build step's Outputs (;-separated) include a header or a source file.

| Parameter | Type | Description |
| --- | --- | --- |
| `outputs` | `string?` |  |

- Returns `boolean`

Defined at line 321.

## Settings and values

### `generator_items`

Item types that generate files during a build, listed per project so the command can say that it needs one build.

Default: `{ "CustomBuild", "Midl", "QtMoc", "QtUic", "QtRcc" }`

Defined at line 14.

### `store_file`

The configuration chosen per solution: by its path, and by its file name for the same solution checked out elsewhere.

Defined at line 20.

## Types

### `utils.vcxproj`

Defined at line 11.

### `utils.vcxproj.Result`

| Field | Type | Description |
| --- | --- | --- |
| `entries` | `table[]` | compile_commands.json entries |
| `generators` | `table<string, integer>` | generator item type to its count |

Defined at line 334.
