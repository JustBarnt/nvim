# `utils.dotnet`

Which MSBuild easy-dotnet's server loads, chosen once at startup from the projects in the folder Neovim opens in. Visual Studio's MSBuild (easy-dotnet's server.use_visual_studio = true) is what builds .NET Framework projects (old-style .csproj), but with it debugging any SDK-style project fails with "The type initializer for 'Microsoft.Build.Shared.XMakeElements' threw an exception" (found 2026-12-03 with SDK 10 and SDK 11). easy-dotnet can't debug .NET Framework projects either way; those are debugged in Visual Studio. NVIM_DOTNET_MSBUILD=vs|sdk skips the detection, e.g. to debug an SDK-style project in a mixed solution. There is no switch command: it would need easy-dotnet's internal options module (see the 5e-3 spec).

Source: `lua/utils/dotnet.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `is_framework_project`

`dotnet.is_framework_project(path)`

True for an old-style (.NET Framework) project file: no Sdk on \<Project> or anywhere else, and a \<TargetFrameworkVersion>. An SDK-style project targeting .NET Framework (net48) builds with the SDK's MSBuild, so it doesn't count.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `boolean`

Defined at line 33.

### `projects`

`dotnet.projects(dir)`

The .csproj files of the projects in `dir`: those its .sln and .slnx files list, which are the ones easy-dotnet builds, or else every .csproj up to three folders deep.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string[]`

Defined at line 49.

### `use_visual_studio`

`dotnet.use_visual_studio(dir)`

easy-dotnet's server.use_visual_studio for a project folder: the NVIM_DOTNET_MSBUILD override, else true when any project there is .NET Framework. A mixed solution gets true, so its Framework projects build. The choice is left in vim.g.dotnet_msbuild ("vs" or "sdk") so it can be checked with :echo g:dotnet_msbuild.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `boolean`

Defined at line 86.

## Internal functions

### `read`

`read(path)`

A file's text, or nil when it can't be opened. Binary mode, so the text is exactly as on disk (CRLF kept).

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string?`

Defined at line 18.

## Types

### `utils.dotnet`

Defined at line 10.
