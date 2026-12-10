# clangd

clangd needs a `compile_commands.json` and the environment of the compiler that built it, and the config finds both
itself, so a CMake or Visual Studio project works without a symlink or a manual step. Use `:ClangdDatabase` when it
picks the wrong database, or none.

The terminal only: VSNeo runs no clangd, Visual Studio has its own IntelliSense.

Code: [`utils.clangd`](../api/clangd.md) (`lua/utils/clangd.lua`), the start-up command in `after/lsp/clangd.lua`, and
the [`utils.msvc`](../api/msvc.md) environment it borrows. A Visual Studio project has no database of its own:
[vcxproj](vcxproj.md) writes one.

## Keys and commands

| Command or key | What it does |
| --- | --- |
| `:ClangdDatabase {folder}` | Use the `compile_commands.json` in that folder for this project, and restart clangd |
| `:ClangdDatabase` | The same, asking for the folder, starting at the project's root |
| `<leader>cD` | `:ClangdDatabase` |

The choice is for the project's root, kept across sessions. A folder without a `compile_commands.json` is refused.

```vim
:ClangdDatabase D:\src\app\build\msvc-debug
```

## Every file's errors

clangd only reports diagnostics for the files you have open; its background index keeps symbols, not errors.
`:ClangdCheck` lists the errors of every file in the project's `compile_commands.json` without opening them: it runs
`clangd --check` on each file, several at once in the background, with the same clangd, flags and MSVC environment as
the editor's clangd, then puts the errors in the quickfix list.

| Command | What it does |
| --- | --- |
| `:ClangdCheck` | Check every file in the current project's database; the errors go to the quickfix list |

- Each entry ends with clangd's diagnostic code, such as `[pp_hash_error]`. A `.clangd` file's `Diagnostics: Suppress`
  takes those codes.
- An error inside a header shows on the file's `#include` line as `in included file: ...`, as the editor shows it.
- Errors only: `clangd --check` doesn't print warnings.
- At the start, a notification says how many files it checks and how long that should take, going by the project's
  last run on this machine: `ClangdCheck: 247 files in the background, 8 at a time. About 2 min, going by the last
  run`. Before a first run it guesses from 4 seconds a file and says so: `... This takes a while: about 2 min, a first
  guess until a run here is timed`.
- At the end, a notification says how many files had errors and how long it took, and names any file clangd couldn't
  run on.
- It runs once at a time; a second `:ClangdCheck` while one runs says how far it is.
- The last run's seconds per file are kept per project root in Neovim's state folder, `clangd-check-times.json`.

## Long template names

clang spells out every template argument in a message, so one fmt error can run to hundreds of characters. In a C or
C++ buffer the message drawn at the line, and each `:ClangdCheck` entry in the quickfix list, fold an argument list
longer than 24 characters to `<…>`:

```text
call to consteval function 'fmt::basic_format_string<…>::basic_format_string<…>' is not a constant expression
```

Shorter lists stay (`std::vector<int>`), and so do `operator<<`, comparisons and a `<` without a matching `>`. The
float (`gl`, or jumping with `]d`) keeps the full message.

## The project root

Each root gets its own clangd process, so projects with different toolchains work side by side. The root of a buffer
is the nearest folder, at or above it, holding any of these; none comes before the others, so a `.git` nearer the file
wins over a `.clangd` further up:

- `.clangd`
- `compile_commands.json`
- `CMakePresets.json`
- `.git`

When none does, the folder of a Visual Studio solution above the file. A file outside every project starts no clangd:
Neovim starts a server only for a buffer with a root.

A root with no database of its own (see below) joins the nearest root above it whose saved database lists a source
file inside it. A library with its own solution, inside a solution that builds it, then shares the outer solution's
clangd and database, as in Visual Studio with the outer solution open:

```text
Root/                      ← root of every file below, once :VcxprojDatabase has run on ConTCP.sln
├── ConTCP.sln
├── ConTCP/
└── LibUtils/
    ├── LibUtils.sln       ← the root LibUtils' files would get alone
    └── LibUtils/
```

Choosing a database for the library's own root (`:ClangdDatabase` there) keeps it separate. Saving a database
restarts clangd for its root and for the roots inside it, so open files move without reopening them.

## Finding the database

The first of these that has a `compile_commands.json` wins:

1. The folder saved for the root with `:ClangdDatabase` (or by `:VcxprojDatabase`).
2. The root, then `build` in it: the two places clangd looks by itself.
3. The `binaryDir` of each CMake configure preset (hidden presets included, `inherits` followed); the newest database
   wins.
4. The newest of `build*/<name>`, `out/<name>` and `out/build/<name>` under the root.

A `.clangd` file that sets `CompilationDatabase` is the project's own answer: it wins, clangd gets no
`--compile-commands-dir` and no notice.

## The toolchain

The compiler is the first entry's in the database, else `CMAKE_CXX_COMPILER` from the `CMakeCache.txt` next to it.

- **`cl` or `clang-cl`**: clangd runs in Visual Studio's environment, taken from `vcvarsall.bat` for the compiler's own
  install, toolset and architecture (`bin\Hostx64\x86\cl.exe` is `x64_x86`). Only the variables clang reads reach it
  (`INCLUDE`, `LIB`, the Windows SDK folders and the like); the rest of that environment would replace Neovim's, `PATH`
  included. And clangd comes from the same Visual Studio when it has the C++ Clang tools, since an older clangd
  crashed on a newer toolset's headers.
- **A name with `gcc`, `g++` or `clang` in it (`clang++`, `x86_64-w64-mingw32-g++`), or `c++` or `cc`**: clangd
  gets `--query-driver` for that compiler.
- **Anything else**: clangd starts without toolchain setup, with a notice.

When the compiler's toolset or install is gone, the environment comes from the install's newest toolset, then from the
newest Visual Studio, and a warning says which. When `vcvarsall.bat` fails, clangd runs without it.

`vcvarsall.bat` takes about 2 s the first time a session meets a toolset, and runs in the background: Neovim stays
usable, and clangd attaches once it is done. After that the environment is cached, and clangd starts at once.

## Notices

The first three come once per root and session, so ten files of one project don't repeat them; the two MSVC ones
once per session for each message.

| Notice | When |
| --- | --- |
| No `compile_commands.json` found | No database by the search above. Names `:ClangdDatabase`, and `:VcxprojDatabase` when a solution is there |
| Unknown compiler | The database's compiler isn't one of the above |
| Project changed since the database was written | `:VcxprojDatabase`'s database is older than one of its projects |
| MSVC toolset not installed | The fallback above |
| `vcvarsall.bat` failed | No Visual Studio environment could be set up; clangd runs without it |

clangd starts only with a C or C++ buffer, so the first notice also comes when Neovim starts, or the working
directory changes, in a C++ project: a Visual Studio solution with a C++ project (`.vcxproj`), or a `CMakeLists.txt`
at its root. A root marker alone (`.git`) says nothing about the language, and neither does a solution of C# projects
only, which gets no notice.

A solution that has .NET projects (C#, VB or F#) as well as C++ ones gets no notice when Neovim starts either: its C++
projects are usually libraries the .NET side uses, such as C++/CLI wrappers and the native code they wrap, and Neovim
is open for the .NET side. The notice comes when a C or C++ file of that solution opens, as clangd starts. A
`CMakeLists.txt` at the root still counts as a C++ project and keeps the start-up notice.

`:LspInfo` shows the command and environment each clangd was started with.

`:LspRestart` (`<leader>cR`) stops the buffer's LSP clients, `:LspRestart clangd` only clangd, and starts them again
fresh once they have exited, in every buffer they served. Use it after a build writes a header clangd couldn't find
(a `#import`'s `.tlh`): Neovim's own `:lsp restart clangd` kept that error.

## What it remembers

The database chosen for each root, in Neovim's state folder, `clangd-databases.json`. It lives there, not in the
project, so it works in repositories you don't own and never shows in git. A missing or damaged file reads as empty:
the search decides again.

```vim
:execute 'edit' stdpath('state') .. '/clangd-databases.json'
```

## Settings

Values on the module, set from Lua before clangd starts, or with `:lua` for one session.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.clangd.store_file` | `clangd-databases.json` in `stdpath("state")` | Where the chosen folders are kept |
| `utils.clangd.root_markers` | `.clangd`, `compile_commands.json`, `CMakePresets.json`, `.git` | What marks a project root |
| `utils.clangd.check_times_file` | `clangd-check-times.json` in `stdpath("state")` | Where `:ClangdCheck` keeps each root's seconds per file |
| `utils.clangd.check_seconds_per_file` | `4` | Seconds one file's check takes, for the first run's guess |
| `utils.clangd.template_fold_length` | `24` | Template argument lists longer than this fold to `<…>` |

```lua
local clangd = require("utils.clangd")
table.insert(clangd.root_markers, "meson.build")
```

`:VcxprojDatabase` finds the root with its own copy of the default markers, so with changed markers it can save its
database for another root than clangd uses.

clangd's own flags (`--background-index`, `--clang-tidy`, `--header-insertion=never`, `--completion-style=detailed`,
`--function-arg-placeholders=1`) are `utils.clangd.base`, at the top of `lua/utils/clangd.lua`; the editor's clangd
and `:ClangdCheck` both start with them.
