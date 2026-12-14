# Visual Studio projects for clangd

`:VcxprojDatabase` writes a `compile_commands.json` for a Visual Studio C++ solution, so clangd works on projects that
have none. Use it in a repository of `.vcxproj` projects; CMake projects already make their own database.

The command is in the terminal only: Visual Studio has its own IntelliSense, and VSNeo runs no clangd. It asks MSBuild
for each file's compiler flags and never builds.

Code: [`utils.vcxproj`](../api/vcxproj.md) (`lua/utils/vcxproj.lua`), which hands the database to
[`utils.clangd`](../api/clangd.md) (`lua/utils/clangd.lua`; [clangd](clangd.md) says how clangd uses it).

## Running it

| Command or key | What it does |
| --- | --- |
| `:VcxprojDatabase` | Write the database for the nearest solution, and give it to clangd |
| `:VcxprojDatabase!` | The same, asking for the configuration again |
| `:VcxprojDatabase {path}` | The same for a solution (`.slnx`, `.sln`) or a `.vcxproj` you name |
| `<leader>cV` | `:VcxprojDatabase` |

Without a path, the command looks for a solution from the current file's folder (Neovim's working directory when there
is no file):

1. The solution whose database the file's clangd already uses. A library with its own solution inside a solution that
   builds it shares the outer solution's clangd ([clangd's project root](clangd.md#the-project-root)), so the command
   rebuilds the outer solution's database. Give the library's solution as the path to build its own.
2. Else the nearest folder at or above it that holds a `.slnx` or `.sln`. All of that folder's solutions are
   candidates.
3. When no folder holds one, the nearest folder at or above it that holds `.vcxproj` files.
4. With several candidates, the command asks which one.

```vim
:VcxprojDatabase D:\src\app\App.slnx
```

## The configuration

MSBuild needs a `Configuration|Platform`, such as `Debug|x64`. The command lists the ones the solution's C++ projects
declare and asks once per solution; `:VcxprojDatabase!` asks again. The answer is kept by the solution's path and by
its file name, so a second checkout of the same solution (a worktree, the other machine) starts from the same choice.

A project that doesn't declare the chosen configuration is left out. When none does, the command says so and writes
nothing.

## The statusline

In a C or C++ file, the statusline shows the configuration its solution's database was built with, such as
`Debug|Win32`. Click it to pick another: it asks as `:VcxprojDatabase!` does and builds the database again. It shows
nothing until a configuration has been picked for the solution. The solution is the one whose database the file's
clangd uses, so a file in a library inside a bigger solution shows the bigger one's configuration. Without such a
database, when a folder holds several solutions, the first with a picked configuration is shown.

In a C# file, the same place shows easy-dotnet's startup project and launch profile, such as `Api [https]`, as
easy-dotnet's server reports them. The startup project is set by running or debugging (`:Dotnet run default`,
`:Dotnet debug default`), as in Visual Studio; a build doesn't set it. The server remembers it, so after one run the
label is there each time Neovim starts. Until then it shows nothing. It needs easy-dotnet's server 3.4 or newer: 3.0
never reports a startup project. easy-dotnet keeps no build configuration (Debug or Release is given to each command)
and has no way to switch the project from outside, so that one has no click.

Update the server from a terminal with Neovim closed (`dotnet tool update -g EasyDotnet`). On Windows,
`:Dotnet _server update` fails with "Access to the path ... is denied": it stops the server but not easy-dotnet's
Roslyn, which runs from the same tool folder.

## What it writes

1. MSBuild comes from the newest Visual Studio that vswhere finds. It needs MSBuild 17.8 or newer, which can print a
   target's items as JSON.
2. Every project is asked at once, about a second each: the target `GetClCommandLines`, the one Visual Studio's
   IntelliSense uses. Each project sees the solution's `SolutionDir`, `SolutionPath`, `SolutionName`,
   `SolutionFileName` and `SolutionExt`, as in Visual Studio, so a project that imports `$(SolutionDir)...` finds it.
3. Each source file (`.c`, `.cc`, `.cpp`, `.cxx`, `.c++`) becomes one entry with the project's own flags and `cl.exe`
   from its toolset. The include path Visual Studio shows as "VC++ Directories" is added as system headers
   (`/imsvc`), so clangd reports no warnings from them. A `Win32` project's entries also get `-m32`: clang parses for
   x64 unless told otherwise, whatever folder `cl.exe` is in. Every entry gets `-D__clang_analyzer__`: clangd parses
   as clang-cl, which defines both `_MSC_VER` and `__clang__`, and some libraries refuse that pair (CryptoPP's
   `config_os.h`: `#error "Unsupported configuration"`) unless `__clang_analyzer__` is defined. `cl.exe` builds the
   project and never sees the flag. If a library changes its code under `__clang_analyzer__` and something goes
   missing in clangd only, this flag is the first suspect.

   The project's intermediate folder (`IntDir`, as MSBuild works it out, e.g. `Debug\`) is added as an include
   folder, after the project's own. It holds what `#import "x.dll"` generates: `cl.exe` reads the DLL's type library
   and writes `x.tlh` and `x.tli` there, but clang can't read a type library (`#import of type library is an
   unsupported Microsoft feature`). Give clang the files of the last build instead:

   ```cpp
   #ifdef __clang__
   #include "x.tlh" // written by the #import below on the last build
   #else
   #import "x.dll" named_guids
   #endif
   ```

   They exist after one build and change only with a rebuild, as in Visual Studio.
4. A file that is in two projects keeps the first project's entry, as clangd takes one command per file.
5. The folder is written under Neovim's cache folder, one per solution: `vcxproj/<solution name>-<hash>`. It holds
   `compile_commands.json`, and `vcxproj.json` that lists the projects it came from.
6. The folder is saved as clangd's database for the project's root and clangd restarts on it.

The root is the nearest folder with `.clangd`, `compile_commands.json`, `CMakePresets.json` or `.git`, else the
solution's folder, the root clangd itself finds for these files.

A notification gives the result: `VcxprojDatabase: 412 files from App.slnx (Debug|x64)`. Notes follow it, as a warning:

- `<project>: MSBuild failed: <first error line>`: the project is missing from the database.
- `<project> generates files while it builds (...): build it once`: the project has custom build steps that write code
  (MIDL, Qt's moc, uic and rcc, or a `CustomBuild` whose outputs are headers or sources). Those files exist after one
  build, as in Visual Studio. A `CustomBuild` that only writes a `.stamp` file, as CMake's projects have, isn't counted.

## An example

One project, `App.vcxproj` in `D:\src\app\App`, with one file, `main.cpp`. Its project file sets only
`<LanguageStandard>stdcpp20</LanguageStandard>`; the rest comes from the props files Visual Studio imports.

For `Debug|x64`, the command runs MSBuild like this (paths shortened):

```text
MSBuild.exe D:\src\app\App\App.vcxproj -nologo -t:GetClCommandLines
  -p:Configuration=Debug -p:Platform=x64
  -p:SolutionDir=D:\src\app\ -p:SolutionPath=D:\src\app\App.slnx -p:SolutionName=App
  -p:SolutionFileName=App.slnx -p:SolutionExt=.slnx
  -getProperty:IncludePath -getProperty:VCToolsInstallDir -getProperty:PlatformTarget
  -getProperty:IntDir -getProperty:ProjectDir
  -getItem:ClCommandLines -getItem:CustomBuild -getItem:Midl -getItem:QtMoc -getItem:QtUic -getItem:QtRcc
```

- `-t:GetClCommandLines` evaluates the project as a build would, up to the point where `cl.exe`'s arguments are known,
  and stops. Nothing is compiled; this project took 0.4 s.
- `-getProperty` and `-getItem` make MSBuild print those values as JSON instead of a build log.
- The `-p:Solution...` values are what Visual Studio sets when it builds through the solution.

MSBuild prints:

```json
{
  "Properties": {
    "IncludePath": "C:\\...\\MSVC\\14.52.37025\\include;;C:\\...\\MSVC\\14.52.37025\\atlmfc\\include;;...;C:\\Program Files (x86)\\Windows Kits\\10\\Include\\10.0.26100.0\\ucrt;...",
    "VCToolsInstallDir": "C:\\Program Files\\Microsoft Visual Studio\\18\\Community\\VC\\Tools\\MSVC\\14.52.37025\\",
    "PlatformTarget": "x64",
    "IntDir": "x64\\Debug\\",
    "ProjectDir": "D:\\src\\app\\App\\"
  },
  "Items": {
    "ClCommandLines": [
      {
        "Identity": "/c /W3 /WX- /D _UNICODE /D UNICODE /EHsc /MD /fp:precise /Zc:wchar_t /Zc:forScope /std:c++20 /permissive- /Fo\"x64\\Debug\\\\\" /external:W3 /Gd /TP /errorReport:queue",
        "Files": "D:\\src\\app\\App\\main.cpp",
        "WorkingDirectory": "D:\\src\\app\\App"
      }
    ]
  }
}
```

Each item in `ClCommandLines` is a group of files that share their flags: `Identity` holds the flags, `Files` the
files (`;`-separated), and `WorkingDirectory` the folder `cl.exe` runs in. A file with its own settings, such as the
one that creates a precompiled header (`/Yc`), gets a group of its own. `IncludePath` is "VC++ Directories". It isn't
in the flags because MSBuild hands it to `cl.exe` through the `INCLUDE` environment variable, which is why the command
asks for it separately. The empty entries (`;;`) in it are skipped.

The project's entry in `compile_commands.json` is put together from those parts, in this order:

```text
"C:/.../MSVC/14.52.37025/bin/Hostx64/x64/cl.exe"
-D__clang_analyzer__
/c /W3 /WX- /D _UNICODE /D UNICODE /EHsc /MD ... /std:c++20 /permissive- ... /TP /errorReport:queue
/I"D:\src\app\App\x64\Debug"
/imsvc"C:\...\MSVC\14.52.37025\include"
/imsvc"C:\...\MSVC\14.52.37025\atlmfc\include"
/imsvc"C:\Program Files (x86)\Windows Kits\10\Include\10.0.26100.0\ucrt"
...
"D:\src\app\App\main.cpp"
```

1. `cl.exe` from `VCToolsInstallDir` and `PlatformTarget`. clangd reads the command as clang-cl because of the name,
   and the path names the toolset, from which [clangd](clangd.md) sets up MSVC's environment. A `Win32` project gets
   `-m32` here.
2. `-D__clang_analyzer__`, for clangd only (see [What it writes](#what-it-writes)).
3. `Identity`, unchanged: the defines, the language standard and the warning flags `cl.exe` would get.
4. The intermediate folder, `ProjectDir` and `IntDir` joined, for the files `#import` writes.
5. Each `IncludePath` folder as a system include (`/imsvc`).
6. The file. A group with several files makes one entry per file, with the same flags.

The entry's `directory` is `WorkingDirectory`, so relative paths such as `/Fo"x64\Debug\\"` resolve as they would for
`cl.exe`; clangd ignores output flags anyway.

## Stale databases

clangd's start checks the projects: when a project file is newer than the database, one notice per root and session
says which projects changed and to run `:VcxprojDatabase`. The command isn't run for you, since it takes seconds of
MSBuild per project.

## What it remembers

Across sessions, in Neovim's state folder, `vcxproj-configurations.json`: the configuration chosen for each solution,
by path and by file name. A missing or damaged file reads as empty: the configuration is asked again. The MSBuild
tasks ([tasks](tasks.md)) list this configuration first.

```vim
:execute 'edit' stdpath('state') .. '/vcxproj-configurations.json'
```

## Settings

Values on the module, set from Lua before the command runs, or with `:lua` for one session.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.vcxproj.store_file` | `vcxproj-configurations.json` in `stdpath("state")` | Where the chosen configurations are kept |
| `utils.vcxproj.generator_items` | `CustomBuild`, `Midl`, `QtMoc`, `QtUic`, `QtRcc` | Item types that make the "build it once" note |

```lua
local vcxproj = require("utils.vcxproj")
table.insert(vcxproj.generator_items, "QtRepc")
```

## Not in this version

- Projects that aren't C++: C# projects need no database.
- One configuration per project: the whole solution uses the one chosen.
- Refreshing the database when a project changes: the notice says so, the command does it.
