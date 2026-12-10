# C#

C# runs on Roslyn, which easy-dotnet starts and talks to: completion, diagnostics, hover, go to definition and
code actions. easy-dotnet also builds, runs, tests and debugs .NET projects through its own server. This page covers
what the config adds to that: which MSBuild the server uses, and how Roslyn loads Visual Studio solutions the way Visual
Studio does, C++/CLI references included.

C# support is in the terminal only: in VSNeo, Visual Studio's own IntelliSense handles C#.

easy-dotnet, with the debugger, loads when Neovim starts in or `:cd`s into a folder holding a `.sln`, `.slnx`,
`.csproj`, `.fsproj` or `.vbproj` (Roslyn then starts before any file opens), when a C#, F#, VB or Razor file opens,
or on `:Dotnet`. A project file further down, with no solution at the top, waits for the first C# file.

Code: [`utils.dotnet`](../api/dotnet.md) (in `lua/utils/dotnet.lua`), the plugin spec in
`lua/plugins/lsp/easy-dotnet.lua`, and `msbuild/cppcli-references.targets`.

## Which MSBuild builds

easy-dotnet's server builds with either Visual Studio's MSBuild or the .NET SDK's, chosen once when Neovim starts,
from the projects in the folder it starts in:

- Any old-style (.NET Framework) project in the folder's solutions: Visual Studio's MSBuild, which is what builds
  them.
- Otherwise: the SDK's. With Visual Studio's, debugging an SDK-style project fails.

`NVIM_DOTNET_MSBUILD=vs` or `sdk` overrides the choice, and `:echo g:dotnet_msbuild` shows it. easy-dotnet can't
debug .NET Framework projects; debug those in Visual Studio.

## How Roslyn loads a solution

easy-dotnet starts one Roslyn per solution, in the solution's folder, and Roslyn loads each of its projects through
MSBuild. Visual Studio gives every project of a solution the solution's properties, `$(SolutionDir)` among them.
Roslyn loads each project on its own, so without help `$(SolutionDir)` is the project's own folder in a C++ project
and the text `*Undefined*` in a C# project. The config gives Roslyn two environment variables, for Roslyn only: builds,
terminals and Visual Studio never see them.

| Variable | Value | What it fixes |
| --- | --- | --- |
| `SolutionDir` | The solution's folder with a trailing `\`, when Roslyn's folder holds a `.sln` or `.slnx` | Imports and output folders relative to the solution, such as `$(SolutionDir).props\Company.props` |
| `CustomAfterMicrosoftCommonTargets` | `msbuild/cppcli-references.targets` | C# projects that reference a C++/CLI project |

MSBuild reads environment variables as properties, and both the C# and the C++ defaults only set `SolutionDir` when
it is empty, so projects see what a solution build gives them. A project that sets `SolutionDir` itself keeps its
own value, as in any build outside Visual Studio.

### Without SolutionDir: files in Miscellaneous Files

A C++ project whose first imports use `$(SolutionDir)` fails to load in Roslyn, and since easy-dotnet's server 3.4 the
C# projects that reference it lose all their files. Those files open as "Miscellaneous Files": analyzer warnings (CA,
RCS) still show, but compiler errors don't, and `K` and `gd` find nothing outside the file. The LSP log (`:lua
=vim.lsp.log.get_filename()`) has the cause:

```
[solution/open] [LanguageServerProjectSystem] Error while loading ...\Lib.vcxproj: The imported project
"...\Lib\.props\Company.props" was not found.
```

To see which project Roslyn put a file in, run this in the file:

```vim
:lua local c = vim.lsp.get_clients({ bufnr = 0, name = "easy_dotnet" })[1]; print(vim.inspect(c:request_sync("textDocument/_vs_getProjectContexts", { _vs_textDocument = { uri = vim.uri_from_bufnr(0) } }, 5000, 0).result))
```

`_vs_label` is the project's name, or `Miscellaneous Files`.

### C++/CLI references

A C# project that references a C++/CLI project (`<ProjectReference Include="..\Lib\Lib.vcxproj" />`) uses its types,
for example `new SomeClrClass()`. Roslyn loads only C# and VB projects, and design-time builds leave project references
to Visual Studio, so those types are unknown to it: `K` shows nothing and `gd` finds nothing.

`msbuild/cppcli-references.targets` adds the C++/CLI project's built assembly as a plain reference during Roslyn's
design-time builds. `K` then shows the class, and `gd` opens Roslyn's decompiled view of it. It needs:

- The C++/CLI project built: Roslyn sees its types as of the last build. After rebuilding it with new members,
  `<leader>cR` restarts Roslyn to pick them up.
- `SolutionDir`, as above: the project's output folder usually hangs off it.
- A platform the C++ project has: a C# project's `AnyCPU` is taken as the C++ project's `x64`, and `x86` as `Win32`.

## Preloading

easy-dotnet starts Roslyn for the folder's solution as Neovim starts, before a C# file is open. Its setup does that
before the config can add the environment, so the config turns easy-dotnet's preload off during setup and runs it
right after, through easy-dotnet's internal `preload_roslyn`. If an easy-dotnet update removes that function, Roslyn
starts with the first C# file instead.
