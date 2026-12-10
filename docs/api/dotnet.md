# `utils.dotnet`

Which MSBuild easy-dotnet's server loads, chosen once at startup from the projects in the folder Neovim opens in. Visual Studio's MSBuild (easy-dotnet's server.use_visual_studio = true) is what builds .NET Framework projects (old-style .csproj), but with it debugging any SDK-style project fails with "The type initializer for 'Microsoft.Build.Shared.XMakeElements' threw an exception" (found 2026-12-03 with SDK 10 and SDK 11). easy-dotnet can't debug .NET Framework projects either way; those are debugged in Visual Studio. NVIM_DOTNET_MSBUILD=vs|sdk skips the detection, e.g. to debug an SDK-style project in a mixed solution. There is no switch command: it would need easy-dotnet's internal options module (see the 5e-3 spec).

Also Roslyn's environment (M.roslyn_env, M.wrap_roslyn): Roslyn loads each project on its own, without the solution, so $(SolutionDir) is what MSBuild guesses (a C++ project's own folder, \*Undefined\* for C#) instead of what Visual Studio passes. Docs: docs/features/csharp.md.

Source: `lua/utils/dotnet.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `is_framework_project`

`dotnet.is_framework_project(path)`

True for an old-style (.NET Framework) project file: no Sdk on \<Project> or anywhere else, and a \<TargetFrameworkVersion>. An SDK-style project targeting .NET Framework (net48) builds with the SDK's MSBuild, so it doesn't count.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `boolean`

Defined at line 37.

### `is_dotnet_dir`

`dotnet.is_dotnet_dir(dir)`

Whether `dir` itself holds a solution or project file (.sln, .slnx, .csproj, .fsproj, .vbproj): one read of the folder, no deeper. lua/plugins/lsp/easy-dotnet.lua loads easy-dotnet at startup, and on :cd, only where this holds.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `boolean`

Defined at line 53.

### `projects`

`dotnet.projects(dir)`

The .csproj files of the projects in `dir`: those its .sln and .slnx files list, which are the ones easy-dotnet builds, or else every .csproj up to three folders deep.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string[]`

Defined at line 70.

### `use_visual_studio`

`dotnet.use_visual_studio(dir)`

easy-dotnet's server.use_visual_studio for a project folder: the NVIM_DOTNET_MSBUILD override, else true when any project there is .NET Framework. A mixed solution gets true, so its Framework projects build. The choice is left in vim.g.dotnet_msbuild ("vs" or "sdk") so it can be checked with :echo g:dotnet_msbuild.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `boolean`

Defined at line 107.

### `roslyn_env`

`dotnet.roslyn_env(root, base)`

The environment Roslyn starts with for a root: `base` (the client's cmd_env) plus - SolutionDir, the root with a trailing backslash, when the root holds a .sln or .slnx (easy-dotnet starts Roslyn

```text
  in the solution's folder), as Visual Studio passes it to every project of a solution. MSBuild reads environment
  variables as properties, and the C# and C++ defaults only set SolutionDir when it is empty. Without it, a C++
  project importing $(SolutionDir)something fails to load, and since easy-dotnet's server 3.4 the C# projects that
  reference it lose all their files to "Miscellaneous Files" (no errors, no K or gd).
```

- CustomAfterMicrosoftCommonTargets, M.cppcli_targets, which every project imports at the end of its targets.

| Parameter | Type | Description |
| --- | --- | --- |
| `root?` | `string` |  |
| `base?` | `table<string, string>` |  |

- Returns `table<string, string>`

Defined at line 137.

### `wrap_roslyn`

`dotnet.wrap_roslyn(name)`

Wraps the Roslyn client's command (vim.lsp.config[name].cmd, a list set by easy-dotnet) in a function that starts it as Neovim would (cwd the root, the client's cmd_env, detached as configured) with M.roslyn_env added and recorded for :LspInfo. Call it after easy-dotnet's setup, which sets the config, and before Roslyn starts. Returns false, changing nothing, when the command isn't a list (already wrapped, or easy-dotnet changed its config).

| Parameter | Type | Description |
| --- | --- | --- |
| `name?` | `string` | the client's name, "easy_dotnet" by default |

- Returns `boolean`

Defined at line 157.

### `preload_roslyn`

`dotnet.preload_roslyn(name)`

Starts Roslyn for the solution chosen for Neovim's folder, before any C# file opens, attached to no buffer. Not easy-dotnet's own preload: it preloads inside its setup, before M.wrap_roslyn can run, and its vim.lsp.start(config) attaches the current buffer. easy-dotnet loads at VimEnter or :cd in a .NET folder (lua/plugins/lsp/easy-dotnet.lua), where that is any file or the empty start buffer, and Roslyn then failed every diagnostic pull for it: "Failed to get language for textDocument/diagnostic" on each BufEnter. C# buffers attach through easy-dotnet's vim.lsp.enable, which reuses this client (same name and root). easy-dotnet.current_solution is internal: when it is gone, nothing preloads and Roslyn starts with the first C# file instead.

| Parameter | Type | Description |
| --- | --- | --- |
| `name?` | `string` | the client's name, "easy_dotnet" by default |

Defined at line 185.

## Internal functions

### `read`

`read(path)`

A file's text, or nil when it can't be opened. Binary mode, so the text is exactly as on disk (CRLF kept).

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string?`

Defined at line 22.

## Settings and values

### `cppcli_targets`

The MSBuild file that gives C# projects their C++/CLI references in Roslyn (its comment says how).

Defined at line 125.

## Types

### `utils.dotnet`

Defined at line 14.
