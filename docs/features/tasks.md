# Tasks

Tasks are builds and other commands that run inside Neovim with Overseer, their errors landing in the quickfix list.
Use them to configure and build a CMake or Visual Studio project, switch git branches, or start CakePHP's debug server
without leaving the editor.

The terminal only: VSNeo has Visual Studio's own build. Overseer finds `package.json` scripts, cargo, just and make
tasks itself; this page covers what the config adds.

Code: [`utils.overseer`](../api/overseer.md) (`lua/utils/overseer.lua`, the templates),
`lua/overseer/component/user/qf_keep_cursor.lua`, and the plugin's entry in `lua/plugins/coding/overseer.lua`.

## Running a task

| Key or command | What it does |
| --- | --- |
| `<leader>or`, `:OverseerRun` | Pick a task and run it |
| `<leader>oo`, `:OverseerToggle` | Show or hide the task list |

The templates look at Neovim's working directory, so `:cd` into the project first. A template that finds nothing says
why in the picker, as "No CMakePresets.json or CMakeUserPresets.json".

## The templates

| Template | Tasks | Needs |
| --- | --- | --- |
| cmake | `cmake configure (<preset>)`, `cmake configure --fresh (<preset>)` and `cmake build (<preset>)`, one set per preset | A `CMakePresets.json` or `CMakeUserPresets.json` at or above the working directory |
| msbuild | `msbuild build`, `rebuild` and `clean <solution> (<configuration>)`, for the active configuration | A `.slnx`, `.sln` or `.vcxproj` and a Visual Studio with MSBuild |
| git checkout | `git checkout <branch>`, one per local branch | A git repository |
| cake | `cake server (debug)` | A CakePHP 2 app: `<app>\Console\cake.bat` one folder below the working directory |

Each preset or configuration is its own entry, so the picker lists them all and filters as you type. MSBuild lists
only the active configuration (below).

### CMake

- Hidden presets are left out. `configure --fresh` starts from an empty cache: CMake keeps the compiler it first picked
  in `CMakeCache.txt`, so changing compilers (MinGW to MSVC) needs it.
- A build preset builds the configure preset it names.
- When a configure preset needs MSVC, the command runs inside `vcvarsall.bat`'s environment, for the preset's
  architecture. A preset needs it when its `architecture` or `toolset` has `"strategy": "external"`, or its compiler is
  `cl` or `clang-cl`. Without it, CMake takes the first compiler on `PATH`.
- A configure task first asks CMake's file API for the project's targets, so the debugger can list executables.

### MSBuild

- As Visual Studio's Build menu, only the active configuration: the one the statusline shows, picked with
  `:VcxprojDatabase` or a click on the statusline ([vcxproj](vcxproj.md)). That is a project configuration
  (`Debug|Win32`); the tasks build the solution configuration that builds it, which in Visual Studio's C++ solutions
  is often named differently (`Debug|x86`). A `.sln` says which in its `ProjectConfigurationPlatforms`; a `.slnx`
  builds `Win32` projects as `x86` unless a project says otherwise (not read here).
- Until a configuration is picked, or when the solution has none that builds it, every configuration is listed.
- The solution is the current file's, as the statusline shows it: a library with its own solution inside a bigger one
  builds the bigger one. Without a file (or a database for it), the solutions around the working directory.
- `GenerateFullPaths` puts full paths in the errors, so they open from anywhere. The whole command:

```pwsh
MSBuild <solution> -nologo -m -v:minimal -t:<Build|Rebuild|Clean> -p:Configuration=<configuration> `
  -p:Platform=<platform> -p:GenerateFullPaths=true
```

### Git checkout

Branches that are checked out in any worktree are left out, as git refuses to check one out twice.

### CakePHP

PHP's built-in server with Xdebug on for every request, started directly instead of with `cake server`. That runs the
same command as a second PHP process under the cake shell, where the flags can't reach it. Run directly, `php.ini` can
keep `xdebug.mode = off` for all other PHP runs. With a `php-debug.ini` next to `php`, the server uses that instead of
`php.ini`. It listens on `127.0.0.1:80` and connects to Xdebug's port as the debugger sets it.

## Errors and the quickfix list

CMake and MSBuild tasks send their output to the quickfix list and open it. When the task ends, Overseer reads the
whole output again to catch errors that span lines, and that moves the quickfix cursor to the first entry. The
`user.qf_keep_cursor` component puts it back where it was, or at the end when it was at the end.

## The debugger's tasks

The debugger uses one of these tasks (`lua/utils/dap.lua`): the CMake target configuration builds the target you pick
in an Overseer task (`cmake --build <folder> --target <name>`, with `--config` for multi-config generators), and
launches it only when the build succeeded. Its errors go to the quickfix list like the others.

To debug the CakePHP app, start its server with `cake.bat`, with Xdebug's debug lines in the ini it reads, and pick
"Listen for Xdebug": each request connects.

## Not in this version

- Building a single project from a Visual Studio solution: the tasks build the solution.
- Choosing other MSBuild properties: the tasks set only configuration, platform and `GenerateFullPaths`.
