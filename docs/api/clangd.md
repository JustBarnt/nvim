# `utils.clangd`

Gives clangd the right compile_commands.json and toolchain for a project, with no symlink or manual step. Everything but vcvars_env and prepare only reads files, so tests run it on fixture folders without a compiler. Manual test projects for every layout: D:\clangd-tests (setup.ps1 rebuilds them, README.md lists the checks).

Source: `lua/utils/clangd.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `saved`

`clangd.saved(root)`

The database folder saved for a root, if any.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

- Returns `string?`

Defined at line 84.

### `save`

`clangd.save(root, dir)`

Saves the database folder for a root. Refuses a folder without compile_commands.json.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `dir` | `string` |  |

- Returns `boolean`: ok
- Returns `string?`: err

Defined at line 92.

### `find_database`

`clangd.find_database(root)`

Finds the folder with the project's compile_commands.json, in this order:

```text
  0. the folder saved for this root with :ClangdDatabase
  1. the root, then root/build (the two places clangd searches by itself)
  2. the binaryDir of each CMake configure preset; the newest database wins
  3. any build*/<name>/ or out/<name>/ or out/build/<name>/ folder; the newest database wins
```

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` | project root |

- Returns `string?`: dir

Defined at line 111.

### `detect_toolchain`

`clangd.detect_toolchain(dir)`

What compiler the build uses: the first entry of compile_commands.json, else CMAKE_CXX_COMPILER from CMakeCache.txt in the same folder.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` | folder with compile_commands.json |

- Returns `utils.clangd.Toolchain?`: toolchain
- Returns `string?`: unknown the compiler found
- Returns `when`: it is not one this recognizes

Defined at line 170.

### `vcvars_arch`

`clangd.vcvars_arch(compiler)`

The vcvarsall.bat argument for an MSVC compiler path: ...\bin\Hostx64\x86\cl.exe is "x64_x86". Default x64.

| Parameter | Type | Description |
| --- | --- | --- |
| `compiler` | `string` |  |

- Returns `string`

Defined at line 215.

### `msvc_toolchain`

`clangd.msvc_toolchain(compiler)`

The Visual Studio install and MSVC toolset a compiler comes from, read from its path: \<install>/VC/Tools/MSVC/\<toolset>/bin/Hostx64/x64/cl.exe. clangd's environment and clangd itself come from these, so headers, libraries and clangd all match what built the project. A clang-cl from Visual Studio (\<install>/VC/Tools/Llvm/...) has an install and no toolset; one from a standalone LLVM has neither.

| Parameter | Type | Description |
| --- | --- | --- |
| `compiler` | `string` | cl.exe or clang-cl path, forward slashes |

- Returns `utils.msvc.Opts`

Defined at line 229.

### `msvc_clangd`

`clangd.msvc_clangd(compiler)`

The clangd that ships with the same Visual Studio install as an MSVC compiler, when that install has the C++ Clang tools. A clangd older than the compiler's STL crashed on it: Visual Studio 2022's clangd 19 on Visual Studio 2026's MSVC 14.52 headers with /std:c++latest (Waku). Matching the install keeps clangd as new as the headers.

| Parameter | Type | Description |
| --- | --- | --- |
| `compiler` | `string` | cl.exe or clang-cl path, forward slashes |

- Returns `string?`

Defined at line 240.

### `toolchain_env`

`clangd.toolchain_env(env)`

The toolchain variables out of a full `set` environment. Names compare without case, as Windows does.

| Parameter | Type | Description |
| --- | --- | --- |
| `env` | `table<string, string>` |  |

- Returns `table<string, string>`

Defined at line 284.

### `vcvars_env`

`clangd.vcvars_env(arch, toolchain, get_env)`

The toolchain variables of vcvarsall.bat's environment (lua/utils/msvc.lua), for running clangd against an MSVC build. Uses the compiler's own install and toolset when given. If that toolset or install is gone (removed since the build), it falls back to the install's newest toolset, then the newest Visual Studio, and says so. `get_env` is msvc.env by default; M.prepare passes msvc.env_async, which makes this async too.

| Parameter | Type | Description |
| --- | --- | --- |
| `arch` | `string` | vcvarsall.bat argument, from vcvars_arch |
| `toolchain?` | `utils.msvc.Opts` | from msvc_toolchain |
| `get_env?` | `fun(arg: string, opts: utils.msvc.Opts): table<string, string>?` |  |

- Returns `table<string, string>?`

Defined at line 304.

### `has_clangd_database_setting`

`clangd.has_clangd_database_setting(root)`

Whether the project's .clangd already names a compilation database, which then wins over ours.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

- Returns `boolean`

Defined at line 340.

### `root`

`clangd.root(source)`

clangd's project root for a buffer or file: the nearest root marker, else the folder of a Visual Studio solution, so :VcxprojDatabase's database applies to it (utils/vcxproj.lua's root() finds the same one). A root with no database of its own becomes the outer root whose saved database lists files in it (covering_root), so one clangd serves the whole solution, as Visual Studio does.

| Parameter | Type | Description |
| --- | --- | --- |
| `source` | `integer\|string` | buffer or file path |

- Returns `string?`

Defined at line 419.

### `solution`

`clangd.solution(root)`

The Visual Studio solution (or .vcxproj) with C++ projects for a root: at or above it, else at or above the cwd while the cwd is inside the root. A repository often keeps its solutions in a subfolder (wxWidgets' build\msw), where Brent starts Neovim, and the root is the repository's.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

- Returns `string?`

Defined at line 448.

### `check_dir`

`clangd.check_dir(dir)`

The same notice for the project in `dir` without opening a file, for Neovim started with no file (`vim`) or a :cd into a project. Only C/C++ projects: a Visual Studio solution, or a CMakeLists.txt at the root; a root marker alone (.git) says nothing about the language. A solution with .NET projects as well gets no notice here (Brent, 2026-12-08: a C# solution with C++/CLI dependencies warned at every start); clangd's own notice still comes when a C/C++ file opens (M.command).

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

Defined at line 499.

### `command`

`clangd.command(root, base)`

clangd's arguments and environment for a project root. When the database or the compiler cannot be worked out, clangd still starts, and a notification says what to do.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `base` | `string[]` | clangd command and its usual flags |

- Returns `string[]`: cmd, table\<string, string>? env

Defined at line 520.

### `prepare`

`clangd.prepare(root)`

The slow part of M.command for `root`, without blocking Neovim: vcvarsall.bat for an MSVC toolchain, about 2 s the first time and cached after. Async: after it, M.command finds the environment cached and returns at once. after/lsp/clangd.lua's root_dir waits for it before clangd starts, since its cmd can't wait without blocking.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

Defined at line 570.

### `use`

`clangd.use(root, dir)`

Saves `dir` as the database folder for a project root and restarts clangd for it. Also used by :VcxprojDatabase (lua/utils/vcxproj.lua) for the database it writes.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `dir` | `string` |  |

Defined at line 618.

### `fold_templates`

`clangd.fold_templates(text)`

A C++ message with its long template argument lists folded to `<…>`: `fmt::basic_format_string<char, const char *, int>::basic_format_string<char[72], 0>` reads `fmt::basic_format_string<…>::basic_format_string<char[72], 0>`. Only a `<` right after a name starts a list; `operator<`, `operator<<`, `a << b`, `a <= b` and a `<` with no matching `>` stay as they are.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |

- Returns `string`

Defined at line 643.

### `inline_diagnostic`

`clangd.inline_diagnostic(diagnostic)`

tiny-inline-diagnostic's `format` (lua/plugins/ui/tiny-inline-diagnostic.lua): for a C or C++ buffer, the message with long template argument lists folded, then the code and source the plugin adds itself when there is no format (`format` replaces its whole text). nil elsewhere, which leaves the plugin's own text. The float (gl, ]d) keeps the full message.

| Parameter | Type | Description |
| --- | --- | --- |
| `diagnostic` | `vim.Diagnostic` |  |

- Returns `string?`

Defined at line 691.

### `parse_check`

`clangd.parse_check(output, file)`

The errors in `clangd --check` output, as quickfix items for `file`. clangd prints each as `E[time] [code] Line N: message`, and an error inside a header as `in included file: ...` on the #include's line, as the editor shows it. Warnings aren't printed. E[ lines with no [code] are clangd's own log, not diagnostics. Long template argument lists are folded (M.fold_templates), so a line of the list fits the window; the file's diagnostic float has the full message.

| Parameter | Type | Description |
| --- | --- | --- |
| `output` | `string` |  |
| `file` | `string` |  |

- Returns `vim.quickfix.entry[]`

Defined at line 714.

### `database_files`

`clangd.database_files(dir)`

The source files of a compile_commands.json, each once, in the database's order.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` | the database's folder |

- Returns `string[]`

Defined at line 733.

### `duration`

`clangd.duration(seconds)`

A duration as the notices say it: seconds under two minutes, else whole minutes.

| Parameter | Type | Description |
| --- | --- | --- |
| `seconds` | `number` |  |

- Returns `string`

Defined at line 767.

### `check_estimate`

`clangd.check_estimate(root, count)`

How long checking `count` files of `root` should take, in seconds: its last run's seconds per file on this machine, or before a first run a guess from M.check_seconds_per_file with M.check_jobs at once.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `count` | `integer` |  |

- Returns `number`: seconds
- Returns `boolean`: measured false for the first run's guess

Defined at line 790.

### `check`

`clangd.check(root)`

Runs `clangd --check` on every file in a root's database, M.check_jobs at a time in the background, with the command, flags and environment the editor's clangd gets (M.command), and puts the errors in the quickfix list. clangd only diagnoses open files, so this is the way to see every file's errors without opening them all.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

Defined at line 812.

### `setup`

`clangd.setup()`

:ClangdDatabase [folder] and \<leader>cD: choose the compile_commands.json folder for the current project. Without a folder, prompts with folder completion, starting at the project root.

Defined at line 920.

## Internal functions

### `read_json`

`read_json(path)`

A JSON file decoded, nil when it is missing or doesn't parse: a compile_commands.json clangd is still writing, or a damaged store, reads as nothing found rather than an error at clangd's start.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `any?`

Defined at line 23.

### `mtime`

`mtime(path)`

A file's modification time in seconds, 0 when missing. Seconds are enough here: it orders build folders by when they were configured, which is minutes apart, not milliseconds.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `integer`

Defined at line 38.

### `has_database`

`has_database(dir)`

Whether a folder holds a compile_commands.json. Only that it exists: reading it is left to clangd and detect_toolchain, so the search over build folders stays cheap.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `boolean`

Defined at line 47.

### `newest`

`newest(dirs)`

The folder among `dirs` whose compile_commands.json was written last: the build configured most recently.

| Parameter | Type | Description |
| --- | --- | --- |
| `dirs` | `string[]` |  |

- Returns `string?`

Defined at line 54.

### `store_key`

`store_key(root)`

Store key for a root: Windows paths compare without case.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

- Returns `string`

Defined at line 68.

### `read_store`

`read_store()`

The database folders chosen with :ClangdDatabase, by project root (store_key). A missing or damaged file reads as empty: the automatic search then decides, as before any choice.

- Returns `table<string, string>`

Defined at line 76.

### `entry_compiler`

`entry_compiler(entry)`

The compiler a compile_commands.json entry runs: arguments[1], or the first word of command (quoted or not).

| Parameter | Type | Description |
| --- | --- | --- |
| `entry` | `table` |  |

- Returns `string?`

Defined at line 152.

### `notify_once`

`notify_once(root, message)`

One notification per root and session, so opening ten files of a project does not repeat it.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `message` | `string` |  |

Defined at line 356.

### `database_keys`

`database_keys(dir)`

The source files of the database in `dir`, as store keys (normalized, lower case on Windows).

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string[]`

Defined at line 375.

### `covering_root`

`covering_root(near)`

The nearest root above `near` whose saved database lists a source file inside `near`, nil when none does. A library with its own solution (Root/LibUtils/LibUtils.sln) inside a solution that builds it (Root/ConTCP.sln) gets the library's folder as its root, but only the outer solution has a database: its files belong to the outer root.

| Parameter | Type | Description |
| --- | --- | --- |
| `near` | `string` |  |

- Returns `string?`

Defined at line 394.

### `first_cpp`

`first_cpp(candidates)`

The first of `candidates` (solutions or .vcxproj files) with a C++ project. A C# solution has none, and clangd has nothing to say about it.

| Parameter | Type | Description |
| --- | --- | --- |
| `candidates` | `string[]` |  |

- Returns `string?`

Defined at line 434.

### `missing_database`

`missing_database(root)`

Says, once per root, that clangd has no database there and how to give it one. A .clangd CompilationDatabase setting is the user's own answer; clangd reads it without help, so it gets no notice.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

Defined at line 464.

### `has_dotnet`

`has_dotnet(solution)`

Whether a solution also has .NET projects (C#, VB, F#). Its C++ projects are then most likely libraries the .NET side uses (C++/CLI wrappers and the native code they wrap), and Neovim is open for the .NET side.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution` | `string` | a .sln, .slnx or .vcxproj |

- Returns `boolean`

Defined at line 484.

### `current_root`

`current_root()`

The project root for the current buffer: its clangd client's root, else the nearest root marker, else the cwd.

- Returns `string`

Defined at line 584.

### `restart`

`restart(root)`

Restarts clangd for a root and for the roots inside it, so a newly saved database folder applies now: an inner root without a database of its own may now belong to this one (M.root). vim.lsp.enable starts clangd again on the FileType event, so this stops the client and fires FileType again in the buffers it served.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |

Defined at line 596.

### `read_check_times`

`read_check_times()`

The saved seconds per file, by root (store_key). A missing or damaged file reads as no runs yet.

- Returns `table<string, number>`

Defined at line 776.

### `save_check_time`

`save_check_time(root, per_file)`

Saves a run's seconds per file for its root, for the next run's estimate (M.check_estimate).

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `per_file` | `number` | seconds |

Defined at line 801.

### `choose`

`choose(dir)`

Saves `dir` as the database folder for the current project and restarts clangd for it.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

Defined at line 914.

## Settings and values

### `base`

clangd and the flags it always gets, before M.command adds the database and toolchain. after/lsp/clangd.lua starts the editor's clangd with them, and :ClangdCheck runs clangd --check with them, so both parse a file the same way.

Defined at line 10.

### `store_file`

Database folders chosen with :ClangdDatabase, per project root. Kept in the state folder, not the project, so it works in repos you don't own and never shows in git status. A field so tests can point it at a temporary file.

Defined at line 63.

### `parse_set`

Parses `set` output (lua/utils/msvc.lua).

Default: `require("utils.msvc").parse_set`

Defined at line 259.

### `root_markers`

Defined at line 365.

### `template_fold_length`

Template argument lists longer than this many characters fold to <…> in the short views of a diagnostic. Shorter ones say something at a glance (std::vector\<int>, std::basic_string\<char>); fmt's format strings spell out every argument's type and run to hundreds.

Default: `24`

Defined at line 635.

### `check_jobs`

How many clangd --check processes run at once. Each parses one translation unit on about one core; leaving one core free keeps the editor responsive while it runs.

Default: `math.max(1, math.min(8, #vim.uv.cpu_info() - 1))`

Defined at line 754.

### `check_times_file`

The last :ClangdCheck's seconds per file, per project root, for the next run's estimate. In the state folder, so per machine: the same project checks at a different speed on another one. Wall time with M.check_jobs at once, so it holds while the machine and the job count stay the same. A field so tests can point it elsewhere.

Defined at line 762.

### `check_seconds_per_file`

Seconds one `clangd --check` of a file takes, for the first run's guess: about 4 at work, on a solution whose files include windows.h, the STL and fmt (247 files took about 2 min, 8 at a time).

Default: `4`

Defined at line 783.

## Types

### `utils.clangd`

Defined at line 6.

### `utils.clangd.Toolchain`

| Field | Type | Description |
| --- | --- | --- |
| `kind` | `"msvc"\|"gnu"` | msvc: cl.exe or clang-cl, needs vcvarsall's environment. gnu: gcc, g++ or clang, use --query-driver |
| `compiler` | `string` | full path when known, forward slashes |

Defined at line 165.
