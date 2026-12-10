# Architecture

How the config's parts work inside, which functions carry them, and why they were built that way: the decisions, the
measurements and what was tried first. What a feature does for its user is on its own page; every function's
signature and comment is in the code reference.

Code: each section names its files and links the functions it describes in the [code reference](api.md).

## Start-up and the two hosts

One `init.lua` serves two hosts: terminal Neovim, and VSNeo, a Visual Studio extension that runs Neovim headless and
sources the same file with `vim.g.vsneo` already set. `init.lua` runs in this order:

1. The version check: Neovim 0.13 or newer, else an error message and `return`.
2. The leaders, `<Space>` and `\`, before lazy.nvim loads, so mappings in plugin specs bind them.
3. `_G.Utils = require("utils")` (next section).
4. `lua/user/options.lua` and `lua/user/filetypes.lua`, in both hosts.
5. The host's own part. VSNeo: `lua/user/vsneo.lua` (VSNeo's `vim.g.vsneo_*` settings) and
   `lua/user/keymaps_vsneo.lua`. Terminal: `lua/user/keymaps_terminal.lua`, `lua/user/commands.lua`,
   `lua/user/diagnostics.lua`, and the setup of focus mode, Notepad++ lines and `:VcxprojDatabase`.
6. `lua/user/keymaps.lua` and `lua/user/autocmds.lua`, in both hosts.
7. lazy.nvim, from `lua/user/lazy.lua`.

lazy.nvim's options differ by host. In VSNeo, `defaults.cond` loads a spec only when it has `vsneo = true`, and the
cond applies to dependencies too. Five specs opt in: nvim-treesitter, nvim-treesitter-textobjects, nvim-surround,
sort.nvim and ts-comments.nvim (`lua/plugins/treesitter.lua`, `lua/plugins/editing/`). VSNeo also turns off
installing missing plugins, the update checker and change detection, and the bootstrap refuses to clone lazy.nvim
there: it says to start the terminal Neovim once instead.

### Plugin builds

Two plugins build from source without downloading with curl:

- nvim-treesitter compiles each parser from a source folder fetched with git (`Utils.treesitter`, see
  [`use_fetched_grammars`](api/treesitter.md#use_fetched_grammars)). The `User TSUpdate` hook that points the parsers
  at those folders is registered from the plugin's `init` and again from its `build`
  ([`register_fetch_hook`](api/treesitter.md#register_fetch_hook)): when lazy.nvim installs a missing plugin at
  start-up, it runs `build` before any `init`.
- blink.cmp's fuzzy matcher is built from source with cargo, in the background
  ([`build`](api/blink.md#build)). cargo takes 3 to 5 minutes, and waiting for it froze Neovim that long, so
  completion keeps blink's Lua matcher until the build is done, then switches.

Decisions:

| Chosen | Why |
| --- | --- |
| One config for both hosts, with VSNeo opting plugins in | Visual Studio owns files, rendering, insert mode and the debugger. A new plugin stays out of VSNeo until someone decides it works there |
| Code that runs in both hosts uses Neovim's API only (`vim.keymap.set`, not `Snacks.keymap`) | Plugin globals don't exist in VSNeo, where most plugins don't load |
| VSNeo never installs anything | It shares the terminal's `nvim-data`: it reads the plugins, parsers and Mason packages the terminal installed |
| `return` on a too-old Neovim, not `os.exit` | Under VSNeo, exiting kills the Neovim process Visual Studio is attached to |

## Utils and module layout

| Folder | Holds |
| --- | --- |
| `init.lua` | Start-up, above |
| `lua/user/` | Options, keymaps, autocmds, commands, filetypes, the lazy.nvim setup, the LSP tool table, VSNeo's settings |
| `lua/plugins/<area>/` | One lazy.nvim spec per plugin, in the areas ui, editing, coding, lsp, formatting, git and dap |
| `lua/utils/` | The modules behind the features, reached as `Utils.<name>` |
| `after/lsp/<server>.lua` | Each language server's settings, named as lspconfig names the server |
| `lua/overseer/component/user/` | An Overseer component, which Overseer finds by its `require` path |
| `scripts/` | `check.ps1`, `check.nu` and the documentation generator |
| `tests/` | The mini.test files, their helpers and fixtures |
| `docs/`, `doc/` | This documentation, as Markdown and as `:help` |

lazy.nvim imports `lua/plugins/*.lua` only, so `lua/plugins/init.lua` imports each area's folder.

`Utils` is a table with a metatable: the first `Utils.clangd` requires `utils.clangd` and keeps it, and a module that
doesn't exist gives an error notification and `nil`. Each module returns one table, and its settings are fields on
that table (`store_file`, `root_markers`, `git_ttl`), set from Lua.

What a module remembers across sessions is a JSON file in `stdpath("state")`: `clangd-databases.json`,
`vcxproj-configurations.json`, `solution-view.json` and `xml-schemas.json`. What it generates goes in
`stdpath("cache")`: Visual Studio databases, MSVC batch files, lemminx's catalog, fetched parser sources.

Decisions:

| Chosen | Why |
| --- | --- |
| `Utils` loads modules on first use | Plugin specs and `after/lsp/` files use `Utils.x` without a `require`, and a module loads only once something needs it |
| Settings as fields on the module, not a `setup(opts)` | A test sets them per case (a temporary store file); a user sets them with `:lua` |
| Remembered choices in the state folder, not the project | They work in repositories you don't own and never show in git |
| A missing or damaged state file reads as empty | It costs the remembered choices, never the feature |

## LSP start-up

Three pieces start the language servers: the tool table `lua/user/lsp.lua`, and the specs of mason.nvim and
nvim-lspconfig in `lua/plugins/lsp/`, which both load at start-up. Each entry of the tool table names a server
(`lsp`), its Mason package (`mason`), and optionally an executable that makes the install unnecessary
(`only_if_missing`). Formatters and debug adapters are entries with only `mason`.

1. mason.nvim puts its `bin` folder on `PATH`, then installs each tool whose package is missing
   ([`wants_install`](api/lsp.md#wants_install)). A tool with `only_if_missing` installs only when no such executable
   is on `PATH`, so clangd from LLVM or Visual Studio wins over Mason's. A finished install fires `FileType` in the
   current buffer 100 ms later, so its server starts without opening another file.
2. nvim-lspconfig's config gives every server the same capabilities ([`capabilities`](api/lsp.md#capabilities):
   Neovim's, folding ranges among them, multiline semantic tokens, snippets and blink.cmp's), sets up
   `:ClangdDatabase`, and calls `vim.lsp.enable` for each `lsp` in the table. Neovim merges each
   server's `after/lsp/<server>.lua` over lspconfig's `lsp/<server>.lua`.
3. On `LspAttach`, [`enable_features`](api/lsp.md#enable_features) turns on what the server supports (omnifunc,
   tagfunc, document colours, code lens; snacks' `words` highlights the symbol under the cursor) and
   [`set_keymaps`](api/lsp.md#set_keymaps) sets the buffer's LSP keys.

Not in the table: rust-analyzer, which comes from rustup and starts through rustaceanvim, and Roslyn, which
easy-dotnet starts. easy-dotnet loads only where .NET is: Neovim started in, or `:cd` into, a folder that holds a
solution or project file ([`is_dotnet_dir`](api/dotnet.md#is_dotnet_dir), which also preloads Roslyn there), a C#,
F#, VB or Razor file, or `:Dotnet`. It brings nvim-dap and its UI (48 ms with nvim-dap-ui), so other folders start
without them. blink lists easy-dotnet's NuGet completion only in `.csproj` and `.fsproj` files: blink loads a
listed source's module before asking whether it's enabled, which would load easy-dotnet in every buffer.

### Function commands and :LspInfo

clangd and qmlls work out their command per project root, so their `cmd` is a function:
`cmd = function(dispatchers, config)` builds the command for `config.root_dir` and starts it with
`vim.lsp.rpc.start`. Neovim keeps only that function in `client.config.cmd`, so the command and environment it started
would be lost. Each such `cmd` calls [`record`](api/lsp.md#record), which keeps them by server name and root, joined
by `\0` (a character no name or path holds): the same server runs once per root.

`:LspInfo` ([`info_lines`](api/lsp.md#info_lines)) shows per client the server's version, the executable, the arguments,
the environment, the root and the buffers. The command comes from the client's table `cmd`, else from what `record`
kept ([`started_by`](api/lsp.md#started_by)). For a Mason `.CMD` shim, [`shim_target`](api/lsp.md#shim_target) reads
the shim and shows the `.exe` it runs.

Decisions:

| Chosen | Why |
| --- | --- |
| One tool table for servers, formatters and adapters | One file says what is installed and what starts |
| Our own `:LspInfo` | lspconfig's is an alias for `:checkhealth vim.lsp`, which shows no executable or environment for a function `cmd`: it couldn't show which clangd ran with which MSVC toolset |
| Mason skips tools with no package (nushell's `nu --lsp`) | Looking up an empty name logged an error at every start |

Mason installs what is missing at every start, so a package whose install failed is tried again at the next start.

## clangd's database and toolchain

What clangd needs, and where the config finds it, is on [clangd](features/clangd.md). The code is in
`lua/utils/clangd.lua`, called from `after/lsp/clangd.lua`.

The root of a buffer comes from [`root`](api/clangd.md#root): the nearest root marker, else the folder of a Visual
Studio solution. `after/lsp/clangd.lua`'s `root_dir` calls it, and Neovim starts one clangd per root. A buffer with no
root starts no clangd: Neovim activates a server only when `root_dir` hands it a root.

For each root, [`command`](api/clangd.md#command) builds clangd's command and environment:

1. clangd's full path, found on Neovim's own `PATH`.
2. The database folder ([`find_database`](api/clangd.md#find_database)). It only checks that a
   `compile_commands.json` exists in each candidate: reading it is left to clangd, so the search stays cheap. None
   found: a notice, and clangd starts as it is.
3. `--compile-commands-dir`, unless the root's `.clangd` sets `CompilationDatabase`.
4. A notice when the database came from `:VcxprojDatabase` and a project changed since
   ([`stale`](api/vcxproj.md#stale)).
5. The compiler ([`detect_toolchain`](api/clangd.md#detect_toolchain)): the first entry's `arguments[1]`, or the first
   word of its `command`, else `CMAKE_CXX_COMPILER` from the `CMakeCache.txt` beside the database. A bare name is
   looked up on `PATH`.
6. For a name containing `gcc`, `g++` or `clang` (`clang++`, `x86_64-w64-mingw32-g++`), or `c++` or `cc`:
   `--query-driver` with that compiler.
7. For `cl` or `clang-cl`: the install and toolset from the compiler's path
   ([`msvc_toolchain`](api/clangd.md#msvc_toolchain): `<install>/VC/Tools/MSVC/<toolset>/bin/...`), the clangd of that
   install when it has one ([`msvc_clangd`](api/clangd.md#msvc_clangd)), and the toolchain variables of
   `vcvarsall.bat`'s environment ([`vcvars_env`](api/clangd.md#vcvars_env)). When the toolset or install is gone,
   `vcvars_env` falls back to the install's newest toolset, then to the newest Visual Studio, and warns once.

Step 7 runs `vcvarsall.bat`, about 2 s the first time per toolset. `command` runs in `after/lsp/clangd.lua`'s `cmd`,
which must return the started client and so can't wait without freezing Neovim. So `root_dir` first runs
[`prepare`](api/clangd.md#prepare) in a `vim.async` task: it detects the toolchain and fills the environment cache
through `msvc.env_async`, and only then calls `on_dir`, which is when Neovim starts clangd. `cmd` then finds the
environment cached. Opening an MSVC project's file stalled Neovim's main loop for 1.8 s before; with `prepare`, the
longest stall is the `:edit` itself (about 0.2 s).

Of `vcvarsall.bat`'s environment, [`toolchain_env`](api/clangd.md#toolchain_env) keeps 14 variables, the ones clang's
MSVC support reads: `INCLUDE`, `EXTERNAL_INCLUDE`, `LIB`, `LIBPATH`, where Visual Studio and the Windows SDK live, and
their versions.

Notices about the database and the compiler come once per root and session, so ten files of one project show one;
the two MSVC ones (toolset not installed, `vcvarsall.bat` failed) once per session for each message. clangd starts
only with a C or C++
buffer, so `VimEnter` and a global `DirChanged` also run [`check_dir`](api/clangd.md#check_dir) on the working
directory, for a C or C++ project only: a Visual Studio solution, or a `CMakeLists.txt` at the root.

`:ClangdDatabase` and `:VcxprojDatabase` both end in [`use`](api/clangd.md#use): it saves the folder for the root and
restarts that root's clients. `vim.lsp.enable` starts clangd on `FileType`, so the restart stops each client and fires
`FileType` again in its buffers 500 ms later.

Decisions:

| Chosen | Why |
| --- | --- |
| One clangd per root | Projects with different toolchains work side by side |
| clangd from the compiler's own Visual Studio install | Visual Studio 2022's clangd 19 crashed on Visual Studio 2026's MSVC 14.52 headers with `/std:c++latest` (Waku). The clangd from the same install is as new as the headers |
| Only the toolchain variables reach clangd | Tried first: `vcvarsall.bat`'s whole environment. It replaced Neovim's, `PATH` included, and clangd failed to start ("Unknown system error -1") |
| The compiler's long path, for MSVC only | CMake can write 8.3 short names (`MSVC/1451~1.362/`), which hide the toolset version. `--query-driver` must keep the database's own spelling, so gcc and clang paths stay as written |
| The notice at start-up and on `:cd` | Neovim is mostly started with no file, so a notice that waits for a C++ buffer comes late |
| `:ClangdCheck` runs `clangd --check` per file, with `M.command`'s command and environment | clangd diagnoses only open files and has no workspace diagnostics. `--check` parses one file as the server would; the same command, `base` flags and vcvars environment keep its errors the editor's. `--check-locations=false` skips its per-token hover and completion tests, most of its run time |
| `vcvarsall.bat` awaited in `root_dir`, not in `cmd` | `root_dir`'s `on_dir` is the one place Neovim waits for before starting a server; a `cmd` function must return the client at once |
| `:ClangdCheck` runs one fewer job than cores, at most 8 | Each check parses one translation unit on about one core; the free core keeps the editor responsive |

## MSVC environments

`Utils.msvc` (`lua/utils/msvc.lua`) runs `vcvarsall.bat`, as a Developer Command Prompt does, for two users: clangd
takes a few variables of the environment, Overseer's CMake tasks run inside the whole of it.

- [`vcvarsall`](api/msvc.md#vcvarsall): the batch file of a given install, else of the newest Visual Studio with the C++
  tools, found with `vswhere` once per session.
- [`call_line`](api/msvc.md#call_line): `call "...\vcvarsall.bat" <arg> [-vcvars_ver=<toolset>] >nul || exit /b 1`.
  The `|| exit /b 1` stops the script when `vcvarsall.bat` fails (a toolset no longer installed), instead of running
  the next line half set up.
- [`env`](api/msvc.md#env): writes a temporary batch file of `@echo off`, the call line and `set`, runs it with
  `cmd.exe /d /c`, and parses the output ([`parse_set`](api/msvc.md#parse_set)). Cached per argument, install and
  toolset; a failure is cached too. It waits for `vcvarsall.bat`, about 2 s.
- [`env_async`](api/msvc.md#env_async): the same through `vim.async`, so Neovim keeps running meanwhile. Callers
  that ask while a run is going await that run; `env` waits for it too. Same cache.
- [`wrap`](api/msvc.md#wrap): a batch file of the call line, the command (quoted for `cmd.exe`) and
  `exit /b %errorlevel%`, kept in `stdpath("cache")/msvc` and named after the first 16 characters of its content's
  SHA-256. The task runs `cmd.exe /d /c <file>`.
- [`arg`](api/msvc.md#arg): the `vcvarsall.bat` argument from this machine's `PROCESSOR_ARCHITECTURE` and the target:
  `x64` when they match, `x64_arm64` when they don't.

Decisions:

| Chosen | Why |
| --- | --- |
| A batch file, not `cmd /c "...\vcvarsall.bat" x64 && set` | `cmd.exe`'s rules for quotes inside `/c` break on the spaces in Visual Studio's path |
| Tasks run `vcvarsall.bat` themselves, inside their own `cmd.exe` | Tried first: passing the environment as a table to the process, which broke starting clangd |
| The task's batch file named after its content | The same command reuses its file, and nothing has to be deleted while a task still runs |

Not handled: a CMake preset or vcpkg triplet that pins a toolset version. The tasks run the default toolset of the
newest Visual Studio, so a project that pins an older one (Waku pins 14.44 in its triplet) can fail to link.

## :VcxprojDatabase

What the command does for its user is on [Visual Studio projects for clangd](features/vcxproj.md). The code is in
`lua/utils/vcxproj.lua`.

1. The solution: the argument, else [`find`](api/vcxproj.md#find) from the current file's folder (or the working
   directory): the nearest folder at or above it with a `.slnx` or `.sln`, else the nearest at or above it with a
   `.vcxproj`. Several: a picker.
2. Its C++ projects, in the solution's order, from `Utils.solution`, the solution view's reader.
3. The configuration: the one remembered for the solution, by its path, else by its file name. Otherwise a picker of
   the projects' `Configuration|Platform` pairs, remembered both ways. `!` asks again.
4. MSBuild from the newest Visual Studio, found with `vswhere` ([`msbuild`](api/vcxproj.md#msbuild)).
5. One MSBuild run per project with that configuration, all started at once in the background
   ([`query`](api/vcxproj.md#query)): `-t:GetClCommandLines`, the properties `IncludePath`, `VCToolsInstallDir` and
   `PlatformTarget`, and the items `ClCommandLines`, `CustomBuild`, `Midl`, `QtMoc`, `QtUic` and `QtRcc`. A project
   without the configuration is skipped.
6. [`convert`](api/vcxproj.md#convert): each `ClCommandLines` item is a group of files sharing their flags. Each C or
   C++ source in it becomes one entry: `directory` is the item's `WorkingDirectory`, `command` is `cl.exe`, the
   flags, `/imsvc"<folder>"` for each `IncludePath` folder, and the file. `cl.exe` is
   `<VCToolsInstallDir>/bin/Hostx64/<PlatformTarget>/cl.exe`, with `Win32` as `x86`
   ([`compiler`](api/vcxproj.md#compiler)).
7. [`finish`](api/vcxproj.md#finish), once every run is back: merges the entries (a file in two projects keeps the
   first, as clangd takes one command per file), writes `compile_commands.json` and `vcxproj.json` (the solution, the
   configuration and its projects) into the solution's folder under `stdpath("cache")`, notifies, and hands the
   folder to clangd through [`use`](api/clangd.md#use).

Later, [`stale`](api/vcxproj.md#stale) compares the projects in `vcxproj.json` with the database's modification time,
for clangd's notice.

Measured with Visual Studio 2026 (MSBuild 18.6): wxWidgets' `wx_base.vcxproj`, 113 files with
precompiled headers, in 1 s. `wx_vc16.sln` gave 26 projects and 1,084 files; a CMake-generated solution gave a
database on which clangd reported no errors.

Decisions:

| Chosen | Why |
| --- | --- |
| MSBuild's `GetClCommandLines` target | Visual Studio's IntelliSense takes each file's flags from it (`Microsoft.Cpp.DesignTime.targets`), and MSBuild 17.8+ prints a target's items as JSON with `-getItem`: the exact command lines, without building and without another tool |
| `IncludePath` added as `/imsvc` | Visual Studio's "VC++ Directories" aren't on the command line. As system headers, they give no warnings |
| `cl.exe`'s path built from `VCToolsInstallDir` | The items' `ToolPath` isn't usable as a path to `cl.exe`. The built path names the install and toolset, which clangd's MSVC setup reads |
| The configuration remembered by path and by file name | A second checkout of the same solution (a worktree, another machine) starts from the same choice |
| `CustomBuild` counted only when its outputs include code | CMake's projects each have a custom build step that reruns CMake and writes a `.stamp` file |
| The statusline's configuration cached: the store until `remember` writes it, each buffer's solution until `remember` or a rename | The statusline draws on every cursor move; `find` walks up the disk and `remembered` decodes JSON |
| The click calls `v:lua.require'utils.vcxproj'.click` through `%@...@` | No global function: the statusline's click syntax accepts a `v:lua` expression, and the test clicks it |
| The `Solution*` properties passed with `-p:` | Visual Studio sets them when it builds through a solution. MSBuild run on a lone `.vcxproj` doesn't, `SolutionDir` falls back to the project's folder, and an import of `$(SolutionDir)...` stops the project's evaluation |

Not handled: a solution configuration that maps to a differently named project configuration. Headers a project
generates while it builds exist only after one build, as in Visual Studio; the command names those projects.

## The solution view

What the view does for its user is on [Solution view](solution-view.md). It has three layers:

| Layer | Code | Holds |
| --- | --- | --- |
| Reading | [`utils.solution`](api/solution.md) | Solutions and project items as a tree of nodes, from the files as text |
| State and rows | [`utils.solution_view`](api/solution_view.md), first half | Open nodes per solution, the rows the picker shows, the way to a file |
| Mode switch | [`utils.solution_view`](api/solution_view.md), from "The mode switch" on | The finder, formatter, actions and config hook Snacks' explorer calls |

`lua/plugins/ui/snacks.lua` points the explorer's `finder`, `format` and `config` at the module, wraps its actions,
and maps `S` and `gs`.

### Reading solutions and projects

[`read`](api/solution.md#read) parses a `.sln` (its `Project(...)` lines and the `NestedProjects` section, where a
project of type `2150E333-...` is a solution folder) or a `.slnx` (`Folder` names, whose paths give the nesting).
Project types come from the file extension. Node ids are stable between reads, so the open nodes survive a re-read.

[`items`](api/solution.md#items) reads what one project holds when the view first opens it: filters for a
`.vcxproj`, folders for C#, VB and F#. It is cached while the project file (and its `.filters`) keep their
modification time, read to the nanosecond so two saves in one second still count. An SDK project's folder is
scanned every time, since its files are the folder's; the scan stops at `max_scan` files.

### State and rows

[`state`](api/solution_view.md#state) keeps one state per solution for the session: the tree, the open node ids, the
file last followed, which projects were read. A changed solution file is read again, and the open ids carry over.
[`items`](api/solution_view.md#items) turns the open part of the tree into rows shaped as Snacks' tree formatter
reads them (`parent`, `last`, `open`, `dir`, `file`). [`reveal`](api/solution_view.md#reveal) opens the way to a file
and records the project's own spelling of its path, so Snacks' reveal, which compares `item.file` exactly, finds the
row.

### The mode switch

Each explorer picker has a mode, `file` or `solution`, and a solution, kept in a table with weak keys by picker
([`picker_state`](api/solution_view.md#picker_state)) and worked out again when its working directory changes.

- [`finder`](api/solution_view.md#finder): Snacks' explorer finder in file mode; the solution's rows in solution mode.
  It also starts the explorer's `follow_file` autocmds (`get_state`), follows the main window's file, starts the git
  read, and during a search returns the whole tree and loads the unread projects.
- [`actions`](api/solution_view.md#actions): every explorer action wrapped, running ours in solution mode and Snacks'
  otherwise; plus `solution_toggle_mode` (`S`) and `solution_choose` (`gs`).
- [`config`](api/solution_view.md#config): Snacks' own config hook first, which sets `actions.confirm`, then ours over
  it.

Every solution-mode call into Snacks runs inside [`guard`](api/solution_view.md#guard), a `pcall`. The first failure
sets `M.broken`: one warning names the step and points at Snacks' changelog and `lua/snacks/explorer/`, and from then
on every wrapper falls through to Snacks' own code for the session. The Snacks internals used are listed at the top of
the mode switch, and the test "Snacks internals the solution view uses" checks each one still exists.

### Marks and redraws

Snacks keeps git status and diagnostics on its file tree, which covers only the working directory, and a solution's
files can lie outside it. So the view keeps its own:

- Git: [`git_update`](api/solution_view.md#git_update) runs `git status` per repository in the background, with the
  arguments Snacks' explorer uses (`--porcelain=v1 --ignored=matching -z -unormal`), when the last read is older than
  `git_ttl` (30 s) or marked dirty by a save inside the repository or the focus coming back.
  [`parse_git_status`](api/solution_view.md#parse_git_status) skips the old path that follows a rename.
- Diagnostics: [`severities`](api/solution_view.md#severities) walks `vim.diagnostic.get()` once per redraw, not per
  row.

`BufWritePost`, `FocusGained` and `DiagnosticChanged` restart one 200 ms timer, so a burst is one redraw. In insert
mode the redraw waits for `InsertLeave`.

During a search, [`load_all`](api/solution_view.md#load_all) reads the projects not read yet, `load_slice_ms` (10 ms)
at a time and at least one project per slice, with a 1 ms timer between slices.

When the folder holds several solutions and none was chosen, the finder asks which, after the explorer settles: it
checks every 20 ms whether the explorer is done and focused, and asks after 50 checks whatever the state.

Measured with every project loaded: wxWidgets' `wx_vc17.sln`, 26 projects and 2,008 files, in 750 ms; its
`samples_vc18.slnx`, 130 projects and 2,270 files, in 1.7 s. Opening one project costs 13 to 29 ms, so projects are
read when they are opened.

Decisions:

| Chosen | Why |
| --- | --- |
| One picker with two modes, its finder and actions dispatching on the mode | One window that swaps its contents, as Visual Studio's Switch Views does. A new explorer would have redone Snacks' file operations, watcher, git and diagnostics; two pickers swapped flashed on every switch |
| Snacks internals allowed, each listed and guarded | Snacks rarely changes them, and a Snacks update must never take the explorer down |
| Read only | Rewriting `.vcxproj` and `.filters` without upsetting Visual Studio needs its own design |
| Project files read as text, no MSBuild | The view opens at once, even for 130 projects |
| A question for several solutions, remembered per folder | Tried first: the first in the folder's listing, which picked one silently |
| Search rows skip the "(not on disk)" check | 2,270 file checks were 130 of the 157 ms a search took to start on the wxWidgets samples; now 22 ms |
| Background loading on a timer, not `vim.schedule` | Callbacks scheduled while Neovim runs its queue run in the same pass: the whole load ran without a turn for keys (218 ms). A timer gives the event loop a turn; now 25 ms at most |
| The question asked once the explorer settles | Asked at once, Snacks' select opened while the explorer was still opening; the explorer then took the focus and the question closed as if cancelled |
| Matches keep their parents only while searching | With `keep_parents` on, the matcher moves the cursor to the first match when it finishes, which undid every cursor move after a redraw |
| One project icon in the language's colour, ` (Project)` after the name | A language icon read as a file |
| The project highlight copied from `SnacksPickerDirectory` when the first row is drawn | A link can't add bold, and the module loads before Snacks defines its groups |

## Overseer templates

What the tasks do for their user is on [Tasks](features/tasks.md). The templates are in `lua/utils/overseer.lua`;
[`setup`](api/overseer.md#setup) registers them after `overseer.setup`. Each template's generator gets Overseer's
working directory and returns ready-to-run tasks, or a string that Overseer shows as the reason there are none.

- CMake ([`cmake_tasks`](api/overseer.md#cmake_tasks)): presets come from the presets files, not from
  `cmake --list-presets`, with `inherits` followed (`Utils.cmake`). [`cmake_cmd`](api/overseer.md#cmake_cmd) wraps the
  command in `vcvarsall.bat`'s environment when the configure preset needs MSVC: an `architecture` or `toolset` with
  `"strategy": "external"`, or `cl` or `clang-cl` as its compiler. A configure task first writes a CMake file API
  query into the build folder, so the debugger can list the build's executables afterwards.
- MSBuild ([`msbuild_tasks`](api/overseer.md#msbuild_tasks)): build, rebuild and clean per solution configuration,
  the one `:VcxprojDatabase` remembered first, with `-p:GenerateFullPaths=true` so error paths open from anywhere.
- git checkout ([`checkout_tasks`](api/overseer.md#checkout_tasks)): one task per local branch, without the branches
  checked out in a worktree, which git won't check out a second time.

Builds share three components: `on_output_quickfix` (opening the list), `user.qf_keep_cursor` and `default`.
`on_output_quickfix` replaces the whole list when the task ends, to parse multi-line errors again, which puts the
quickfix window back on its first entry. `user.qf_keep_cursor` (`lua/overseer/component/user/qf_keep_cursor.lua`)
records the cursor as output arrives and puts it back. It records during the run, not only on exit, because Overseer
may replace the list before this component's own `on_exit` runs.

Decisions:

| Chosen | Why |
| --- | --- |
| Overseer for builds, Snacks terminals for watch-only processes | Builds need their errors in the quickfix list; a watcher only needs a terminal |
| One task per preset, configuration or branch | Overseer's picker lists them all and filters as you type. A form with an enum field offers the values only through completion, after you start typing |
| CMake inside `vcvarsall.bat` when the preset needs MSVC | Without it CMake takes the first compiler on `PATH`, which may not be MSVC, and a project that needs MSVC stops |
| The MSBuild task list built in order, not sorted | `table.sort` isn't stable, and the solution's own order should stay after the remembered configuration |
| No CakePHP server task: `cake.bat` starts the server | A task ran `php -S` directly, without the cake shell, so `-d` flags could reach it. Watches then raised PHP errors on the next page, which never happened with the server `cake.bat` starts, so the task and the debugger config that used it were removed |

## The XML catalog and validation filters

What the user sees is on [XML](features/xml.md). The code is `lua/utils/xml.lua`, started from
`after/lsp/lemminx.lua`, and two settings for large files.

Visual Studio gives a document its schema by matching the document's namespace (`xmlns`) against the
`targetNamespace` of every schema in its schema cache. lemminx reads OASIS catalogs instead, and nothing fills one. So
every time lemminx starts, its `before_init` rebuilds a catalog ([`build`](api/xml.md#build)):

1. The schema folders ([`schema_dirs`](api/xml.md#schema_dirs)): Visual Studio's cache (`Xml\Schemas` of the newest
   install of any edition, found with `vswhere`), the personal folder `nvim-data\xml\schemas`, and the folders added
   with `:XmlSchemaAdd`.
2. [`scan`](api/xml.md#scan): every `.xsd` up to ten folders deep. [`read_schema`](api/xml.md#read_schema) reads the
   first 16 KB of each, where the root element's `targetNamespace` and the `xs:include` lines are.
3. [`pick`](api/xml.md#pick): one schema per namespace. A file another schema of the namespace includes is dropped
   first. What still has several files takes the saved choice, else the first by path, and is a conflict.
4. [`catalog_lines`](api/xml.md#catalog_lines): one `<uri name="<namespace>" uri="<file>"/>` per namespace, sorted,
   written to `stdpath("cache")/lemminx/catalog.xml`. lemminx's `xml.catalogs` lists it, then
   `~/.config/xml/catalog.xml` when that exists.

Three namespaces are fixed ([`fixed`](api/xml.md#fixed)): XSL is bound to the XSLT 2.0 schema's W3C URL, and XML
Schema and the `xml` namespace are left to lemminx. Conflicts are asked about later, on attach
([`check_buffer`](api/xml.md#check_buffer)): only for the namespaces the document declares, once per namespace and
session. The answer is saved, the catalog rebuilt and lemminx restarted, since it caches grammars.

[`validation_filters`](api/xml.md#validation_filters) keeps MSBuild's files (`.vcxproj`, `.props`, `.targets` and the
rest) on their schema for completion and hover, without schema validation.

Large files: `Utils.treesitter.xml_indent` sets `indentexpr` to `XmlIndentGet(v:lnum,0)` for xml, xsd, xslt and svg,
and `lua/plugins/treesitter.lua` gives them indent folds instead of Treesitter's
([`is_xml`](api/treesitter.md#is_xml)). The config's `queries/xml/injections.scm` replaces nvim-treesitter's XML
injections with its comment injection alone. `lua/user/options.lua` sets `redrawtime` to 10000. nvim-origami only
draws the folded lines: its fold provider, which set LSP or Treesitter folds over the config's, is off.

On a 5.2 MB file of items nested five deep (`D:\clangd-tests\xml-test`), each edit froze Neovim for about 1.6 s.
nvim-treesitter's XML injections did it: three of its four patterns (SVG `<style>` and `<script>`, phpMyAdmin
`<pma:table>`) match every element with content, then compare the tag's name, and are `injection.combined`, which
collects regions from the whole document. So every reparse, even of the visible lines alone, ran them over all 5 MB.
With the comment injection alone, a reparse of the visible lines after an edit takes 9 to 14 ms. Treesitter folds
added a reparse of the whole tree after each edit, 0.44 s even then.

Measured on a generated file of 12-line records: a new line took 5.8 s at 2.4 MB with nvim-treesitter's indent, 27 ms
with Neovim's own, 65 ms at 10 MB. Opening a 10.2 MB file freezes Neovim about 5 s for Treesitter's first pass: 5.0 s
with Treesitter folds, 5.4 s with indent folds, 6.1 s without folds. Once that pass is done, typing stays under 25 ms
per key. lemminx attaches in the background (1.8 s at 2.4 MB) and changes neither number.

Decisions:

| Chosen | Why |
| --- | --- |
| A catalog generated from Visual Studio's cache and personal folders | Visual Studio's own `catalog.xml` is its own format, not the OASIS catalog lemminx reads; the schemas in its cache can be pointed to |
| Rebuilt on every lemminx start | A new schema needs no config change |
| Several schemas for one namespace: ask | Brent's choice over newest-wins. Asked when a document uses the namespace, not at start-up: Visual Studio's cache alone has a few, for schemas you may never open |
| Included files dropped before conflicts | A schema split into files (MSBuild's `Microsoft.Build.xsd` includes its Core file) needs no answer |
| XSL bound to XSLT 2.0 | lemminx binds no XSLT schema to a stylesheet by itself (tested: no `xsl:` completion). 2.0 covers the 1.0 stylesheets too; Visual Studio's `xslt.xsd` is 1.0 only. 3.0 was bound first, until a test with planted mistakes (2026-12-08) showed lemminx can't read it (XSD 1.1): it reported 84 errors in the schema and validated nothing, and its completion was every XSL element wherever the cursor was (78 under `xsl:stylesheet`, against 2.0's 15 declarations). lemminx downloads the schema once into `~/.lemminx/cache` |
| The personal folder outside the dotfiles repository | Schemas from elsewhere aren't the repository's to publish |
| No schema validation in MSBuild files | Any element name is a property or an item type, and `Condition` goes on any of them, which the schema can't say: 19 errors in its own `Microsoft.Build.CommonTypes.xsd`. Visual Studio reports none of these either |
| XML indented by Neovim's `XmlIndentGet`, with 0 as its second argument | nvim-treesitter's `indentexpr` collects the indent captures of the whole file on every call, cached per tree root, and every edit makes a new root. With 1, `XmlIndentGet` finds tags through regex syntax groups, which Treesitter highlighting replaces, and indents nothing |
| `redrawtime` 10000 | Treesitter's background parse gives up for good once it has used `redrawtime` in total, and the file stays unhighlighted: 10 MB needs about 5 s, the default is 2 s. It parses in 3 ms slices, so the screen isn't blocked |
| Highlighting kept on large files | Brent keeps highlighting at the cost of the first pass |
| XML folds by indent | Treesitter folds reparse the whole tree after every edit (0.44 s at 5 MB). XML's indentation is its structure, so indent folds close the same elements |
| XML injects comments only | nvim-treesitter's other XML injections cost 1.6 s per edit at 5 MB. They only highlight CSS and JavaScript inside SVG and SQL in phpMyAdmin dumps, which Brent doesn't use |
| nvim-origami's fold provider off, everywhere | It set LSP folds, else Treesitter's, after the config's own, so XML got Treesitter folds back. Other languages fold by Treesitter now, not by their language server. Its foldtext is what it's kept for |

SchemaStore isn't used: it covers JSON, YAML and TOML only.

## qmlls

What the user sets up is on [QML](features/qml.md). The command comes from [`cmd`](api/qml.md#cmd) in
`lua/utils/qml.lua`, called from `after/lsp/qmlls.lua`'s function `cmd` and recorded for `:LspInfo`:

1. qmlls from the Qt kit ([`qt_dir`](api/qml.md#qt_dir)): `QTDIR` when set, else the newest version's MSVC 64-bit kit
   under `C:\Qt`, versions compared number by number so 6.12 is newer than 6.9. No kit: `qmlls` from `PATH`, with a
   warning.
2. `--no-cmake-calls`.
3. `-I` for each import path that exists, without repeats: `WAKU_QML_MODULES`, the root's `modules` folder, and the
   default Waku config home's `modules`.
4. `-d` with the kit's documentation folder, for hover.

The root markers are `shell.qml` and `.git`, so each Waku config home is a root with its own qmlls and its own
`modules` folder. Warnings come once per session: no Qt found; a `WAKU_QML_MODULES` that doesn't exist, has no `waku`
module, or whose `waku` module has no `.qmltypes` yet (configured but not built); and a file that imports Waku's
modules while `WAKU_QML_MODULES` isn't set.

Measured completion inside `Rectangle { }`, in a file importing QtQuick, `waku` and `waku.widgets`:

| qmlls | Items | Qt types | Waku's `Panel` |
| --- | --- | --- | --- |
| Qt's, with `-I` Waku's modules | 352 | Yes | Yes |
| Qt's alone | 306 | Yes | No |
| Qt's with `--bare` | 84 | No | Yes |

Decisions:

| Chosen | Why |
| --- | --- |
| Qt's qmlls, not Mason's | A qmlls from a Qt installation finds that Qt's QML modules by itself. Mason's is a standalone build with no Qt behind it: QtQuick's types are missing, as with `--bare` |
| Import paths as `-I` | `.qmlls.ini` has no import-path key |
| Waku's modules from `WAKU_QML_MODULES` | Set per machine: the build folder differs between machines and presets |
| `--no-cmake-calls` | qmlls otherwise starts CMake builds of the project in the background while you edit |
| `shell.qml` as a root marker | A shell's own modules (Octalia's `qs.*`) are found without settings |

## Notepad++ lines

What the user sees is on [Notepad++ line numbers](features/npp.md). The code is `lua/utils/npp.lua`.

Notepad++ ends a line at every CRLF, LF or lone CR. Neovim reads a file with one line ending, so a lone CR inside a
line is a character, and each one puts Neovim's line numbers one behind. The module maps between the two without
changing the buffer:

1. On `BufReadPost` of a `.log` file, [`build`](api/npp.md#build) runs `rg` on the file on disk, in the background:
   a CR not followed by LF (a PCRE2 lookahead), with `--text` so binary bytes don't stop it. The output is the sorted
   list of Neovim lines that hold a lone CR, one entry per CR, parsed in plain Lua as it arrives in chunks.
2. [`npp_line`](api/npp.md#npp_line): the Notepad++ line of a position is its Neovim line, plus the lone CRs on earlier
   lines (a binary search in the list), plus those before the cursor in its own line.
3. [`position`](api/npp.md#position) goes the other way, for `:NppLine`, with a binary search over Neovim lines.
4. A write rebuilds the index; a wiped buffer forgets it. The statusline item has score 75 in `Utils.statusline`'s
   layout.

The index is used only while the buffer is unmodified ([`ready`](api/npp.md#ready)). Under `fileformat=unix`, a CR at
the end of a line is part of a CRLF and ends the line in Notepad++ too, so it doesn't count.

Measured on a 0.83 GB log: the index in 1.1 s, the longest freeze 48 ms, the statusline item 0.002 ms.

Decisions:

| Chosen | Why |
| --- | --- |
| Map the numbers, keep the buffer as read | Changing the line endings would change the file |
| `rg` on the file, in the background | Logs run to several GB; Neovim never scans the text |
| `modified`, not `b:changedtick`, says the index still fits | Plugins bump the tick after a read without changing the text |
| `.log` files only | Logs are the files whose Notepad++ line numbers get passed on |

## Focus mode and the data flow analysis

What the user sees is on [Focus mode](features/focus.md). Two parts, kept apart so the analysis tests on plain strings
with no editor state:

| Part | Code | Does |
| --- | --- | --- |
| Editor side | [`utils.focus`](api/focus.md) | The toggle, the timer, the extmarks, `DataFlowDim`, clearing in insert mode |
| Analysis | [`utils.dataflow`](api/dataflow.md), `lua/utils/dataflow/` | A buffer and a position in, the ranges to fade and the variable's occurrences out |

### The editor side

`CursorMoved`, `TextChanged`, `BufEnter` and `InsertLeave` call [`schedule`](api/focus.md#schedule), which restarts
the buffer's own timer: [`update`](api/focus.md#update) runs once the cursor has rested `delay` (100 ms). `update`
analyzes the cursor as it is then, in normal mode only, so a result can't belong to an older position.
[`render`](api/focus.md#render) clears the buffer's namespace and sets the new extmarks in the same step:
`DataFlowDim` on the faded ranges at priority 1000, above Treesitter (100) and semantic tokens (125), setting only
the foreground so bold and italic stay; `LspReferenceText` on the occurrences, at 1001. `InsertEnter` and `BufLeave`
clear, `BufWipeout` closes the buffer's timer, and `ColorScheme` blends `DataFlowDim` again
([`set_highlight`](api/focus.md#set_highlight)).

### The analysis

[`analyze`](api/dataflow.md#analyze) parses the cursor's line only, so a large file's injections aren't all parsed,
takes the language at the cursor (`language_for_range`, which is how a `<script>` in Svelte or HTML gets JavaScript),
and hands that tree to [`analyze_tree`](api/dataflow.md#analyze_tree). That walks up from the node at the cursor to
the smallest enclosing function (a closure is a function of its own) and runs three passes:

1. Build: `core.lua`'s [`builder`](api/dataflow.core.md#builder) and the language's rules (`lua.lua`, `php.lua`,
   `cs.lua`, `cpp.lua`, `js.lua`) split the function into units (each parameter, each statement, each loop or `if`
   header), resolve every name to a variable through block scopes, and note what each unit reads and writes. A write
   is strong when it replaces the value (`x = e`) and partial when it changes part of it (`t.k = e`, a call that may
   change `t`). A closure's writes to outer variables count at every call in the function
   ([`calls_run_closures`](api/dataflow.core.md#buildercalls_run_closures)).
2. Flow: reaching definitions in program order ([`exec_unit`](api/dataflow.md#exec_unit)). A strong write replaces the
   writes reaching its variable, a partial one joins them, both branches of an `if` reach the code after it
   ([`merge`](api/dataflow.md#merge)), and a loop runs until the state entering it stops growing
   ([`exec_loop`](api/dataflow.md#exec_loop)). A `goto` switches to
   [`flow_insensitive`](api/dataflow.md#flow_insensitive): every write reaches every read of its variable.
3. Slice: from the unit at the cursor, backward along [`deps`](api/dataflow.md#deps) (the writes reaching what it
   reads, and the headers controlling it) and forward along their reverse ([`dependents`](api/dataflow.md#dependents)),
   with [`reach`](api/dataflow.md#reach) stopping at units already in the slice, which also ends a loop's cycles. A
   read slices from the writes reaching it; a write, from itself; a declaration without a value (`var x;`), from every
   write of the variable.

Every unit outside the slice is faded. An `if` or loop header controls the units in its body, and after a branch
that can leave (`return`, `break`, `throw`) the header controls the rest of the block too
([`after_exit`](api/dataflow.core.md#builderafter_exit)).

Measured over real code, the analysis at every identifier: 93,000 in this config, snacks.nvim and nvim-dap (Lua),
slowest 33 ms; 55,212 in VSNeo's 213 `.cs` files, slowest 30 ms; 110,072 in Waku's 573 C++ files, slowest 24 ms; 79
JavaScript and TypeScript files with Svelte among them. None raised an error.

Decisions:

| Chosen | Why |
| --- | --- |
| Real flow, not name matches | `table.insert(set, el)` never mentions `other`, so matching names would fade the `return` that `other` reaches through `el` and `set`. Flowistry's demo, ported to Lua, is the acceptance test |
| When unsure, keep it bright | Hiding a real flow is worse than showing an extra line, the trade-off Flowistry makes |
| Treesitter only, inside one function | No language server needed: it works in any buffer and in headless tests |
| Reaching definitions, not "anything that wrote the variable" | `local orig_len = #set` reads `set` before the loop changes it; without program order it would stay bright when focusing the last `#set` |
| Units as exact ranges, not lines | A parameter can fade inside a bright signature, and a header apart from its body |
| Calls known not to change their arguments, per language | The call rule is where most extra brightness comes from: without the list, `print(set)` counts as changing `set` |
| clangd's semantic tokens for C++ call arguments | They say exactly which arguments a call can change, and Neovim already holds them: 0.004 to 0.025 ms per position. A fresh request took 1.1 to 2.1 s, so the tokens are only read, never requested |
| No `textDocument/documentHighlight` | It matches names, not flow, and it is asynchronous, so the analysis would wait on the server. Roslyn, lua_ls and intelephense were probed too: none told the rules anything new |
| A timer of its own, not `updatetime` | The old version set the global `updatetime` to 300 |
| The old fading stays until the new one is ready | The old version cleared on every cursor move and redrew on `CursorHold`: it flickered |
| An error notifies once per session | A bug in the analysis would otherwise repeat on every cursor move |

## The cheat sheet

What the user sees is on [Cheat sheet](features/cheatsheet.md). The code is `lua/utils/cheatsheet.lua`, in two
halves: pure functions that take tables and return tables, and the float that draws them.

1. [`cards`](api/cheatsheet.md#cards) reads `nvim_get_keymap` and `nvim_buf_get_keymap` for each mode in `modes`.
   Visual is read as `x`, since `v` also lists select-mode mappings.
2. [`collect`](api/cheatsheet.md#collect) turns them into rows. The key comes from `keytrans(lhsraw)`: `lhs` holds
   the leader as a literal space, and `keytrans(lhs)` would escape the `<` of an lhs that is already half notation
   (`<C-W> ` becomes `<lt>C-W>...`). The leader is then written `<leader>` and `<C-H>` as `<C-h>`, as which-key
   and the specs write keys.
3. [`group`](api/cheatsheet.md#group) puts each row on a card by the longest prefix in `Utils.ui.key_groups`, and
   [`filter`](api/cheatsheet.md#filter) narrows the cards for `/`.
4. [`layout`](api/cheatsheet.md#layout) takes the cards and a width and returns each card's column and line, as the
   statusline's `fit` takes widths and returns names. The editor side renders each card to lines of exactly the card
   width, then joins the columns line by line, recording each segment's byte range for its extmark.

Decisions:

| Chosen | Why |
| --- | --- |
| A module of the config's own, not NvChad's `ui` | NvChad's cheat sheet is built on its theme system (base46) and can't be taken alone |
| Read the mappings when it opens | Never stale; a plugin spec's `keys` show before the plugin loads, since lazy.nvim maps them at start |
| Cards per which-key group | How the keys are already thought of; by file scatters related keys, by mode makes one huge card |
| Group names in `Utils.ui.key_groups` | which-key's spec and the cheat sheet read one list, so they can't drift apart |
| Neovim's defaults shown | `nvim_get_keymap` can't tell them from the config's; leaving them out would need a list of the defaults |
| Header colours from the theme's groups, set again on `ColorScheme` | Follows whatever colour scheme is loaded, as the statusline does |

## The test harness

How to run the checks is in the project's `CLAUDE.md` and `Get-Help scripts/check.ps1 -Full`. Inside:

`tests/minit.lua` sets the environment every child inherits: the config folder is this repository
(`XDG_CONFIG_HOME` its parent, `NVIM_APPNAME` its folder name), data, state and cache go to `.tests/xdg`, and
`NVIM_CONFIG_TEST=1` is set. mini.nvim is cloned into `.tests/deps`. Under `NVIM_CONFIG_TEST`:

- Mason installs nothing, and nvim-treesitter compiles no parser.
- blink.cmp isn't built; completion uses its Lua matcher.
- lazy.nvim's lockfile goes to the data folder, not the repository.

Each test case starts its own child Neovim with `tests/helpers.lua`'s `H.start`: `-u NONE`, the repository on the
runtimepath, then `init.lua` sourced after start-up, the way VSNeo sources it. `H.start` wraps `vim.keymap.set` to log
every mapping, and with `vsneo = true` sets `g:vsneo` and stubs the `vsneo` API, `:Sethandler` and `:Vsc`, recording
each call.

`scripts/check.ps1` runs four checks: stylua, a headless start in each host (any output is a failure), the
documentation, and the tests. It passes `-File` and `-Filter` to `minit.lua` as `NVIM_TEST_FILES` and
`NVIM_TEST_FILTER`, and `NVIM_TEST_PARSERS`: the real data folder's `site`, appended to the runtimepath read only, for
parsers Neovim doesn't bundle (PHP). The tests run as a child process writing to the same console, so each result
shows as the case finishes.

The documentation generator (`scripts/docs.lua`, `scripts/docs/`) writes `doc/` from `docs/`, the code reference from
`lua/utils/` and the keymaps cheat sheet from both hosts:

- The converter (`scripts/docs/vimdoc.lua`) handles the Markdown these pages use and fails, naming the page and line,
  on anything else. Its tags are `config-<page>-<slug>` with GitHub's heading slugs, so a link to
  `page.md#heading` becomes `|config-page-heading|` without a lookup table, and a broken link is found by comparing
  links with tags.
- The code reference (`scripts/docs/api.lua`) reads top-level functions only, public and local, with their comments
  and annotations.
- The cheat sheet (`scripts/docs/keymaps.lua`) starts one child Neovim per host, in turn, each loading the config as
  the tests do and writing the global mappings it set.

Decisions:

| Chosen | Why |
| --- | --- |
| A child Neovim per case, sourcing `init.lua` after start-up | Each case starts from a clean config, as VSNeo starts it |
| Separate data folders | A test run never touches the plugins, lockfile or shada of the Neovim you use. Tried first: the lockfile in the repository, which every test run rewrote |
| Any output from a headless start fails it | A clean start prints nothing, so a warning can't pass unnoticed |
| A `-File` or `-Filter` that matches nothing fails | mini.test passes a run with no case, so a typo would pass |
| An error while collecting tests exits 1 | It stopped `MiniTest.run` before the reporter that quits, and the headless run waited forever |
| Generated documentation committed, kept current by the check | GitHub shows it, and a fresh clone has `:help` without running anything |

## History

The config began in March 2025, moving to Neovim's built-in LSP client. On 2026-12-01 it was rewritten from scratch,
in steps on a separate worktree: the skeleton with VSNeo's opt-in loading and the test harness, the shared base,
editing plugins and Treesitter, language servers with clangd's database and toolchain, then debugging, git, UI and
tasks. The rewrite replaced the old config on 2026-12-03.

The features grew out of daily work after that: focus mode, XML schemas, PHP debugging and Notepad++ lines on
2026-12-04, qmlls, `:VcxprojDatabase` and MSBuild tasks on 2026-12-05, and the solution view on 2026-12-06. This
documentation followed on 2026-12-06 and 2026-12-07.
