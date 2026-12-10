# `utils.msvc`

The MSVC toolchain environment from vcvarsall.bat, which Visual Studio and its Developer Command Prompt set up before running compilers. Used by clangd (only the variables it reads) and by overseer's CMake tasks (the whole environment, so cl.exe and link.exe run).

Source: `lua/utils/msvc.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `vswhere`

`msvc.vswhere()`

vswhere.exe, which the Visual Studio installer puts in the same place for every version.

- Returns `string`

Defined at line 24.

### `vcvarsall`

`msvc.vcvarsall(install)`

vcvarsall.bat of `install`, or of the newest Visual Studio with the C++ tools (found with vswhere, cached).

| Parameter | Type | Description |
| --- | --- | --- |
| `install?` | `string` |  |

- Returns `string?`

Defined at line 34.

### `call_line`

`msvc.call_line(arg, opts)`

The batch line that sets up the environment. `|| exit /b 1` makes a failed vcvarsall.bat (a toolset that is no longer installed) fail the script, rather than run the next line in a half-set-up environment.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` |  |
| `opts?` | `utils.msvc.Opts` |  |

- Returns `string?`

Defined at line 69.

### `arg`

`msvc.arg(target, host)`

The vcvarsall.bat argument for building for `target` on this machine: the target alone when it matches the host ("x64"), else host_target ("x64_arm64": ARM64 binaries built on an x64 machine).

| Parameter | Type | Description |
| --- | --- | --- |
| `target` | `string` | "x64", "arm64" or "x86" |
| `host?` | `string` | defaults to this machine |

- Returns `string`

Defined at line 87.

### `parse_set`

`msvc.parse_set(output)`

Parses `set` output into a table. Names can hold `_` and `(`, as in ProgramFiles(x86) and VSCMD_ARG_TGT_ARCH.

| Parameter | Type | Description |
| --- | --- | --- |
| `output` | `string` |  |

- Returns `table<string, string>`

Defined at line 96.

### `env`

`msvc.env(arg, opts)`

The whole environment vcvarsall.bat sets up for `arg`, cached per argument, install and toolset. vcvarsall.bat takes about 2 s, and this waits for it: M.env_async doesn't.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` | vcvarsall.bat argument (see M.arg) |
| `opts?` | `utils.msvc.Opts` |  |

- Returns `table<string, string>?`

Defined at line 150.

### `env_async`

`msvc.env_async(arg, opts)`

M.env without blocking Neovim: async, so call it inside a vim.async task, which waits here while vcvarsall.bat runs. Shares M.env's cache.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` | vcvarsall.bat argument (see M.arg) |
| `opts?` | `utils.msvc.Opts` |  |

- Returns `table<string, string>?`

Defined at line 172.

### `wrap`

`msvc.wrap(cmd, arg, opts)`

A command that runs `cmd` inside vcvarsall.bat's environment, as a Developer Command Prompt would: a batch file that calls vcvarsall.bat, then the command. cmd.exe sets the environment up itself, so no environment table is passed to the process (passing vcvars' environment as a table broke starting clangd at work). The batch file is kept in Neovim's cache folder, named after its content, so the same command reuses it.

| Parameter | Type | Description |
| --- | --- | --- |
| `cmd` | `string[]` |  |
| `arg` | `string` | vcvarsall.bat argument (see M.arg) |
| `opts?` | `utils.msvc.Opts` |  |

- Returns `string[]?`: cmd nil when Visual Studio is not found

Defined at line 212.

## Internal functions

### `install_vcvarsall`

`install_vcvarsall(install)`

vcvarsall.bat's path in an install, with backslashes, for the cmd.exe command line it goes into.

| Parameter | Type | Description |
| --- | --- | --- |
| `install` | `string` |  |

- Returns `string`

Defined at line 18.

### `env_key`

`env_key(arg, opts)`

The cache key of one vcvarsall.bat environment: its argument, install and toolset.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` |  |
| `opts` | `utils.msvc.Opts` |  |

- Returns `string`

Defined at line 119.

### `run_env`

`run_env(arg, opts, run)`

Runs vcvarsall.bat for `arg` and parses the environment it leaves, or nil when it fails. A temporary batch file rather than `cmd /c "...vcvarsall.bat" x64 && set`, because cmd's rules for quotes inside /c break on the path's spaces. `run` starts the process and waits for it: synchronously for M.env, through vim.async for M.env_async.

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` |  |
| `opts` | `utils.msvc.Opts` |  |
| `run` | `fun(cmd: string[]): vim.SystemCompleted?` |  |

- Returns `table<string, string>?`

Defined at line 130.

### `quote`

`quote(word)`

A word quoted for cmd.exe when it holds a space, quote or a character cmd.exe treats specially (& | < > ^). Inside quotes cmd.exe reads those literally, and a quote is written as two.

| Parameter | Type | Description |
| --- | --- | --- |
| `word` | `string` |  |

- Returns `string`

Defined at line 200.

## Types

### `utils.msvc`

Defined at line 6.

### `utils.msvc.Opts`

| Field | Type | Description |
| --- | --- | --- |
| `install?` | `string` | Visual Studio install folder ("C:/Program Files/Microsoft Visual Studio/18/Community"). Default: the newest, from vswhere |
| `toolset?` | `string` | MSVC toolset version ("14.44" or "14.44.35207"), passed as -vcvars_ver. Default: the install's newest |

Defined at line 11.
