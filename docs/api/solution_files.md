# `utils.solution_files`

\<leader>ff with a solution loaded: every file in the solution, as Visual Studio's Go to File lists them, instead of only the files under Neovim's current folder. `<A-s>` (insert) or `S` (normal) switches between this solution view and the folder view, Snacks' own files picker. The view is shared with the explorer's (lua/utils/solution_view.lua): each picker opens in the mode the explorer last showed for that solution, and a switch here moves an open explorer too. Terminal only: Snacks isn't loaded in VSNeo. Spec: https://claude.ai/artifact/7EeirDn5owwdnp3xtetfH2

Snacks internals used (the rest is its public picker API): picker.title and picker:update_titles(), to count the projects loading in the title; picker.list:set_target(), to keep the cursor when the list refreshes. The test "Snacks internals the files picker uses" in tests/test_solution_files.lua names the one that moved.

Source: `lua/utils/solution_files.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `items`

`solution_files.items(state, show_project)`

The rows: every file with a path in the solution, from the solution items and the projects read so far; one row per file (by its path in lower case), naming every project that holds it. A file whose path couldn't be worked out (a macro, a wildcard) has no path and is left out. Sorted by relative path, ignoring case. With `show_project` false, typing matches the path alone.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `show_project?` | `boolean` | default true |

- Returns `utils.solution_files.Item[]`

Defined at line 74.

### `finder`

`solution_files.finder(opts, ctx)`

The solution view's finder (source `solution_files`): the rows of M.items for `opts.solution`, starting the load of the projects not read yet.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `snacks.picker.Config\|{ solution: string, show_project?: boolean }` |  |
| `ctx` | `snacks.picker.finder.ctx` |  |

- Returns `utils.solution_files.Item[]`

Defined at line 211.

### `format`

`solution_files.format(item, picker)`

A row: Snacks' file formatter (icon, path relative to the solution's folder), then the project names dimmed, unless the source's `show_project` is false.

| Parameter | Type | Description |
| --- | --- | --- |
| `item` | `utils.solution_files.Item` |  |
| `picker` | `snacks.Picker` |  |

- Returns `snacks.picker.Highlight[]`

Defined at line 227.

### `toggle`

`solution_files.toggle(picker)`

`<A-s>` and `S`: closes this view and opens the other with the text typed so far. To the solution view: the solution found for Neovim's current folder, asked for first when the folder has several and none is chosen; with no solution, a note and nothing else.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

Defined at line 287.

### `files`

`solution_files.files()`

`<leader>ff`: the solution view when Neovim's current folder has a solution (the only one, or the one chosen for the folder) last shown in solution mode, or never shown; otherwise the folder view.

Defined at line 326.

## Internal functions

### `relative`

`relative(dir, path)`

`path` relative to `dir`, with "../" for each folder up: a solution in wxWidgets\build\msw lists ../../src/..., and typing then matches the source tree, not the drive and user folders an absolute path starts with. Another drive: `path` itself. Parts compare in lower case: Windows paths ignore case, and a project may spell the solution's folder differently.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |
| `path` | `string` |  |

- Returns `string`

Defined at line 50.

### `progress`

`progress(state)`

The solution's projects: how many, and how many are read.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |

- Returns `integer`: total
- Returns `integer`: loaded

Defined at line 134.

### `refresh`

`refresh(picker)`

Runs the finder again, the cursor kept on its row (as the explorer's refresh does: without a target, the list starts again at its first row).

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

Defined at line 158.

### `load`

`load(picker, state)`

Reads the projects not read yet in the background (view.load_all), refreshing the list every M.refresh_ms and once at the end.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `state` | `utils.solution_view.State` |  |

Defined at line 170.

### `set_title`

`set_title(picker, state)`

Puts the loading count in the picker's title ("Loading 42/130 projects") until every project is read. picker.title and update_titles() are Snacks internals (snacks.picker.core.picker): Snacks has no public way to change a title after the picker opens. Scheduled, as the finder can run inside Snacks' async task.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `state` | `utils.solution_view.State` |  |

Defined at line 191.

### `short`

`short(path)`

The view's name for a title: the solution's file name, or the folder's last two parts.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 238.

### `open_solution`

`open_solution(solution_path, pattern)`

Opens the solution view.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution_path` | `string` |  |
| `pattern?` | `string` | the text typed so far |

Defined at line 249.

### `open_folder`

`open_folder(candidates, pattern)`

Opens the folder view: Snacks' files picker in Neovim's current folder, with the switch keys. Titled with the view only when the folder has a solution to switch to.

| Parameter | Type | Description |
| --- | --- | --- |
| `candidates` | `string[]` | the folder's solutions |
| `pattern?` | `string` | the text typed so far |

Defined at line 263.

### `share_mode`

`share_mode(solution_path, mode)`

Remembers `mode` for the solution and moves every open explorer showing it to that mode.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution_path` | `string` |  |
| `mode` | `"file"\|"solution"` |  |

Defined at line 276.

## Settings and values

### `refresh_ms`

Milliseconds between list refreshes while projects load; the list fills in at this pace, and once more at the end.

Default: `300`

Defined at line 19.

### `win`

The keys that switch views, for both pickers' `win`: `<A-s>` in the input (insert and normal mode), `S` in normal mode. `<C-s>` stays Snacks' split-open.

Defined at line 28.

### `actions`

The actions both views add, for their `actions`.

Defined at line 318.

## Types

### `utils.solution_files`

Defined at line 16.

### `utils.solution_files.Item:`

| Field | Type | Description |
| --- | --- | --- |
| `file` | `string` | absolute, as the solution spells it |
| `text` | `string` | what typing matches: the path relative to the solution's folder, then the projects |
| `project?` | `string` | the projects that hold the file, ", " between them; nil for a solution item |

Defined at line 25.
