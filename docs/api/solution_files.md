# `utils.solution_files`

\<leader>ff, g/ and \<leader>sw with a solution loaded: every file in the solution, as Visual Studio's Go to File lists them, and grep over those files, instead of only what is under Neovim's current folder. `<A-s>` (insert) or `S` (normal) switches between this solution view and the folder view, Snacks' own files, grep and grep_word pickers. The view is shared with the explorer's (lua/utils/solution_view.lua): each picker opens in the mode last used for that solution, and a switch here moves an open explorer too. Terminal only: Snacks isn't loaded in VSNeo. Spec: https://claude.ai/artifact/7EeirDn5owwdnp3xtetfH2

Snacks internals used (the rest is its public picker API): picker.title and picker:update_titles(), to count the projects loading in the title; picker.list:set_target(), to keep the cursor when the list refreshes; snacks.picker.source.grep's grep(opts, ctx), the grep finder run with the solution's folders. The test "Snacks internals the files picker uses" in tests/test_solution_files.lua names the one that moved.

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

Defined at line 115.

### `search_dirs`

`solution_files.search_dirs(state)`

What grep searches: the folders holding the solution's files, each one level deep (rg gets folders, not files: the files of wx_vc17 would take 157,840 characters of arguments, its 50 folders 3,576). Matches in files the solution doesn't list are dropped by M.keep with `listed`. Folders whose arguments pass M.max_args: the folder holding them all, searched whole; on several drives there is none, so the folders that fit.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |

- Returns `utils.solution_files.Search`

Defined at line 215.

### `finder`

`solution_files.finder(opts, ctx)`

The files view's finder (source `solution_files`): the rows of M.items for `opts.solution`, starting the load of the projects not read yet.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `snacks.picker.Config\|{ solution: string, show_project?: boolean }` |  |
| `ctx` | `snacks.picker.finder.ctx` |  |

- Returns `utils.solution_files.Item[]`

Defined at line 353.

### `grep_finder`

`solution_files.grep_finder(opts, ctx)`

The grep view's finder (source `solution_grep`): nothing until every project is read (the title counts them), then Snacks' grep over M.search_dirs' folders. M.keep, the source's transform, drops what the solution doesn't list.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `snacks.picker.grep.Config\|{ solution: string }` |  |
| `ctx` | `snacks.picker.finder.ctx` |  |

- Returns `snacks.picker.finder.result`

Defined at line 368.

### `keep`

`solution_files.keep(item, ctx)`

The grep view's transform: false, which drops the match, when its file isn't one the solution lists.

| Parameter | Type | Description |
| --- | --- | --- |
| `item` | `snacks.picker.finder.Item` |  |
| `ctx` | `snacks.picker.finder.ctx` |  |

- Returns `false?`

Defined at line 400.

### `format`

`solution_files.format(item, picker)`

A files row: Snacks' file formatter (icon, path relative to the solution's folder), then the project names dimmed, unless the source's `show_project` is false.

| Parameter | Type | Description |
| --- | --- | --- |
| `item` | `utils.solution_files.Item` |  |
| `picker` | `snacks.Picker` |  |

- Returns `snacks.picker.Highlight[]`

Defined at line 412.

### `toggle`

`solution_files.toggle(picker)`

`<A-s>` and `S`: closes this view and opens the other of the same kind with what was typed (the matcher's pattern and the finder's search: live grep types into the search). To the solution view: the solution found for Neovim's current folder, asked for first when the folder has several and none is chosen; with no solution, a note and nothing else.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

Defined at line 478.

### `open`

`solution_files.open(kind, typed)`

Opens a picker of `kind`: the solution view when Neovim's current folder has a solution (the only one, or the one chosen for the folder) last shown in solution mode, or never shown; otherwise the folder view.

| Parameter | Type | Description |
| --- | --- | --- |
| `kind` | `utils.solution_files.Kind` |  |
| `typed?` | `utils.solution_files.Typed` |  |

Defined at line 521.

### `files`

`solution_files.files()`

`<leader>ff`: the solution's files, or Snacks' files picker (M.open).

Defined at line 530.

### `grep`

`solution_files.grep()`

`g/`: grep in the solution's files, or Snacks' grep (M.open).

Defined at line 535.

### `grep_word`

`solution_files.grep_word()`

`<leader>sw`: the word under the cursor, as a whole word and fixed text, in the solution's files or with Snacks' grep_word (M.open). Taken now, so a switch keeps this word rather than the one under the cursor in the picker.

Defined at line 541.

## Internal functions

### `relative`

`relative(dir, path)`

`path` relative to `dir`, with "../" for each folder up: a solution in wxWidgets\build\msw lists ../../src/..., and typing then matches the source tree, not the drive and user folders an absolute path starts with. Another drive: `path` itself. Parts compare in lower case: Windows paths ignore case, and a project may spell the solution's folder differently.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |
| `path` | `string` |  |

- Returns `string`

Defined at line 91.

### `short`

`short(path)`

The view's name for a title: the folder's last two parts, or the whole path when it is that short.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 175.

### `common_dir`

`common_dir(dirs)`

The deepest folder holding all of `dirs`, as the first one spells it; nil when they are on different drives.

| Parameter | Type | Description |
| --- | --- | --- |
| `dirs` | `string[]` |  |

- Returns `string?`

Defined at line 186.

### `progress`

`progress(state)`

The solution's projects: how many, and how many are read.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |

- Returns `integer`: total
- Returns `integer`: loaded

Defined at line 258.

### `refresh`

`refresh(picker)`

Runs the finder again, the cursor kept on its row (as the explorer's refresh does: without a target, the list starts again at its first row).

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

Defined at line 286.

### `load`

`load(picker, state, slices)`

Reads the projects not read yet in the background (view.load_all), refreshing the list once at the end and, with `slices`, every M.refresh_ms meanwhile.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `state` | `utils.solution_view.State` |  |
| `slices` | `boolean` |  |

Defined at line 299.

### `set_title`

`set_title(picker, state, note)`

Puts the loading count ("Loading 42/130 projects"), else `note`, in the picker's title after its base. picker.title and update_titles() are Snacks internals (snacks.picker.core.picker): Snacks has no public way to change a title after the picker opens. Scheduled, as the finder can run inside Snacks' async task.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `state` | `utils.solution_view.State` |  |
| `note?` | `string` |  |

Defined at line 321.

### `picker_state`

`picker_state(opts)`

The solution's state for a picker, or nil after a note when the solution can't be read.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `{ solution: string }` |  |

- Returns `utils.solution_view.State?`

Defined at line 340.

### `open_solution`

`open_solution(kind, solution_path, typed)`

Opens the solution view of `kind`.

| Parameter | Type | Description |
| --- | --- | --- |
| `kind` | `utils.solution_files.Kind` |  |
| `solution_path` | `string` |  |
| `typed?` | `utils.solution_files.Typed` |  |

Defined at line 428.

### `open_folder`

`open_folder(kind, candidates, typed)`

Opens the folder view of `kind`: Snacks' own picker in Neovim's current folder, with the switch keys. Titled with the view only when the folder has a solution to switch to.

| Parameter | Type | Description |
| --- | --- | --- |
| `kind` | `utils.solution_files.Kind` |  |
| `candidates` | `string[]` | the folder's solutions |
| `typed?` | `utils.solution_files.Typed` |  |

Defined at line 450.

### `share_mode`

`share_mode(solution_path, mode)`

Remembers `mode` for the solution and moves every open explorer showing it to that mode.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution_path` | `string` |  |
| `mode` | `"file"\|"solution"` |  |

Defined at line 466.

## Settings and values

### `refresh_ms`

Milliseconds between list refreshes while projects load; the file list fills in at this pace, and once more at the end. Grep waits for the end instead: a refresh would start rg again.

Default: `300`

Defined at line 21.

### `max_args`

Characters of folder arguments grep passes to rg before it searches the folder holding them all instead. Windows caps a command line at 32,767 characters; the rest is room for rg's other arguments.

Default: `30000`

Defined at line 25.

### `win`

The keys that switch views, for every picker's `win`: `<A-s>` in the input (insert and normal mode), `S` in normal mode. `<C-s>` stays Snacks' split-open.

Defined at line 69.

### `actions`

The actions every view adds, for their `actions`.

Defined at line 511.

## Types

### `utils.solution_files`

Defined at line 17.

### `utils.solution_files.Kind`

One of: `"files"|"grep"|"grep_word"`.

Defined at line 28.

### `utils.solution_files.KindSpec`

| Field | Type | Description |
| --- | --- | --- |
| `source` | `string` | the solution view's Snacks source |
| `title` | `string` | the first word of both views' titles |
| `folder` | `fun(opts: table)` | the folder view: Snacks' own picker |
| `opts?` | `table` | more options for the solution view |

Defined at line 34.

### `utils.solution_files.Item:`

| Field | Type | Description |
| --- | --- | --- |
| `file` | `string` | absolute, as the solution spells it |
| `text` | `string` | what typing matches: the path relative to the solution's folder, then the projects |
| `project?` | `string` | the projects that hold the file, ", " between them; nil for a solution item |

Defined at line 66.

### `utils.solution_files.Search`

| Field | Type | Description |
| --- | --- | --- |
| `dirs` | `string[]` | rg's path arguments |
| `recursive` | `boolean` | false: only the files directly in each folder (--max-depth=1) |
| `note?` | `string` | why the search differs from the solution's folders, for the title |
| `listed` | `table<string, boolean>` | the solution's files, normalized and in lower case |

Defined at line 208.

### `utils.solution_files.Typed`

| Field | Type | Description |
| --- | --- | --- |
| `pattern?` | `string` | what the matcher filters with |
| `search?` | `string` | what the finder searches (live grep's typed text, grep word's word) |

Defined at line 423.
