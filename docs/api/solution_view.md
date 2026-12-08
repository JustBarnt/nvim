# `utils.solution_view`

The solution view: Snacks' explorer in a second mode, showing a Visual Studio solution as Solution Explorer does. This part is the finder's data: which nodes are open, the rows the picker shows, and opening the way to a file. The mode switch inside the explorer comes on top of it. Spec: https://claude.ai/artifact/KskXq75AZbnvY6CSo1yyoo

Rows are tables shaped as Snacks' tree formatter and explorer read them (snacks.picker.format.tree and the explorer's own items): `parent` and `last` draw the tree, `open` and `dir` the folder icons, `file` the file icon and what opening a row opens. Those field names are Snacks internals; the guard in the mode switch catches a change.

Source: `lua/utils/solution_view.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `state`

`solution_view.state(path)`

The view's state for a solution, kept for the session so the open nodes survive closing the explorer and switching modes. Read again when the solution file has changed; open ids carry over, as they are stable.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `utils.solution_view.State?`: state
- Returns `string?`: err

Defined at line 90.

### `reset`

`solution_view.reset()`

Forgets every state, as a new session would.

Defined at line 117.

### `is_open`

`solution_view.is_open(state, node)`

Whether a node shows its children. The solution starts open and everything else closed, as Solution Explorer opens a solution, so `state.open` only stores the exceptions: an open project or filter, a closed solution.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `node` | `utils.solution.Node` |  |

- Returns `boolean`

Defined at line 151.

### `items`

`solution_view.items(state, marks, all)`

The rows the picker shows: every node whose parents are all open, depth first, in Solution Explorer's order. With `marks`, file rows carry git's status and the worst diagnostic, in the fields Snacks' file formatter draws (`status`, `ignored`, `severity`), as the file view's rows do.

With `all` (a search), every node as if open, for the matcher to narrow; a project not read yet adds no children (M.load_all reads them in the background, so a search never waits for a whole solution).

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `marks?` | `utils.solution_view.Marks` |  |
| `all?` | `boolean` |  |

- Returns `utils.solution_view.Row[]`

Defined at line 182.

### `load_all`

`solution_view.load_all(state, on_done, on_slice)`

Reads every project's items in the background, a slice at a time, calling `on_slice` after each slice and `on_done` once all are read. The wxWidgets samples (130 projects) take 1.7 s in one go, which a search would freeze for. Projects read for the tree already count as read. Called while a load runs (the explorer's search and the files picker both start one), the callbacks join that load. Nothing left to read: neither is called.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `on_done?` | `fun()` |  |
| `on_slice?` | `fun()` |  |

Defined at line 247.

### `set_open`

`solution_view.set_open(state, id, open)`

Opens or closes a node, storing only what differs from the default (see M.is_open): closing the solution is stored as false, closing anything else removes its entry. Written as branches, not `a and false or nil`: that idiom gives nil when its middle is false, and the closed solution was never stored.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `id` | `string` |  |
| `open` | `boolean` |  |

Defined at line 296.

### `toggle`

`solution_view.toggle(state, id)`

Opens a closed node or closes an open one: \<CR> and l on a row that holds others. A node not loaded (inside a project not read yet) is left alone; the view only toggles rows it shows, which are loaded.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `id` | `string` |  |

Defined at line 310.

### `close_all`

`solution_view.close_all(state)`

Closes everything below the solution, which stays open.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |

Defined at line 319.

### `find`

`solution_view.find(state, id)`

A loaded node by id: the solution's tree and the items of projects read so far.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `id` | `string` |  |

- Returns `utils.solution.Node?`

Defined at line 327.

### `reveal`

`solution_view.reveal(state, path)`

Opens the way to a file: its solution folders, its project and its filters, so the row shows. The solution's own nodes (a project file, a solution item) first; then the projects that may hold it (solution.may_contain), in the tree's order. Returns the file's node id, or nil when no project lists it (the open nodes are left as they were).

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.solution_view.State` |  |
| `path` | `string` |  |

- Returns `string?`

Defined at line 341.

### `parse_git_status`

`solution_view.parse_git_status(root, out)`

Parses `git status --porcelain=v1 -z` output. A rename or copy is followed by its old path, a chunk with no status of its own, which is skipped: read as an entry, a path like "ab cd.txt" would pass for status "ab".

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` | the repository, normalized |
| `out` | `string` |  |

- Returns `table<string, string>`: files, { prefix: string, status: string }[] dirs

Defined at line 428.

### `git_update`

`solution_view.git_update(root, on_change)`

Reads a repository's status in the background when it is older than M.git_ttl or marked dirty; `on_change` runs when the result differs from the last one.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `on_change?` | `fun()` |  |

Defined at line 454.

### `git_dirty`

`solution_view.git_dirty(path)`

Marks every repository holding `path` (or all, without one) to be read again on the next refresh.

| Parameter | Type | Description |
| --- | --- | --- |
| `path?` | `string` |  |

Defined at line 494.

### `git_status_of`

`solution_view.git_status_of(key)`

Git's status for a lower-case path, from the repositories read so far: its own, else its folder's.

| Parameter | Type | Description |
| --- | --- | --- |
| `key` | `string` |  |

- Returns `string?`

Defined at line 506.

### `severities`

`solution_view.severities()`

The worst diagnostic severity of each file with diagnostics, by lower-case path.

- Returns `table<string, integer>`

Defined at line 522.

### `remembered_mode`

`solution_view.remembered_mode(solution_path)`

The view a solution was last shown in, nil the first time. By the solution's path in lower case: the same solution opened through another spelling of its path is still the same solution.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution_path` | `string` |  |

- Returns `"file"|"solution"|nil`

Defined at line 596.

### `remember_mode`

`solution_view.remember_mode(solution_path, mode)`

Remembers the view for a solution, so \<leader>e opens it there next time. Called on every switch (S, gs), not on exit: a crash or a closed terminal keeps the last choice.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution_path` | `string` |  |
| `mode` | `"file"\|"solution"` |  |

Defined at line 604.

### `remembered_solution`

`solution_view.remembered_solution(candidates)`

The solution chosen for the folder that holds `candidates`, if it is still one of them.

| Parameter | Type | Description |
| --- | --- | --- |
| `candidates` | `string[]` | normalized paths, all in one folder |

- Returns `string?`

Defined at line 613.

### `remember_solution`

`solution_view.remember_solution(solution_path)`

Remembers which solution a folder with several shows, by the folder (Brent: ask the first time, then keep the choice until gs). Keyed by the folder, not the cwd: starting Neovim in a subfolder below it finds the same choice.

| Parameter | Type | Description |
| --- | --- | --- |
| `solution_path` | `string` |  |

Defined at line 625.

### `solution_for_cwd`

`solution_view.solution_for_cwd(cwd)`

The solutions for a folder and the one it shows: the candidates are the solutions in the nearest folder at or above `cwd` that has any; the solution is the only candidate, or the one chosen for their folder before, else nil. The explorer and the files picker (lua/utils/solution_files.lua) both ask here, so they never disagree.

| Parameter | Type | Description |
| --- | --- | --- |
| `cwd` | `string` |  |

- Returns `string[]`: candidates
- Returns `string?`: solution

Defined at line 646.

### `picker_state`

`solution_view.picker_state(picker)`

The picker's mode and solution, worked out again when its cwd changes. One solution, or one chosen for its folder before: shown in the mode last used for it, else in solution mode, as Visual Studio opens a solution. Several and none chosen yet: the file view until M.choose_solution has asked, which the finder does by itself the first time; the choice then holds, across sessions, until gs.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

- Returns `utils.solution_view.PickerState`

Defined at line 657.

### `guard`

`solution_view.guard(name, fn, ...)`

Runs `fn`; an error turns the solution view off for the session with one warning that names the step and where to look, instead of breaking the explorer.

| Parameter | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |
| `fn` | `fun(...): ...` |  |

- Returns `...`

Defined at line 680.

### `finder`

`solution_view.finder(opts, ctx)`

The explorer's finder: Snacks' own in file mode; in solution mode the rows of M.items, after opening the way to the main window's file when it changed since the last time (so closing a node with h doesn't reopen it).

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `snacks.picker.Config` |  |
| `ctx` | `snacks.picker.finder.ctx` |  |

Defined at line 747.

### `format`

`solution_view.format(item, picker)`

Rows: a file through Snacks' file formatter (its icon, git status and diagnostics); the solution, solution folders, projects and filters drawn here, as they have no file of their own to show.

| Parameter | Type | Description |
| --- | --- | --- |
| `item` | `snacks.picker.Item` |  |
| `picker` | `snacks.Picker` |  |

- Returns `snacks.picker.Highlight[]`

Defined at line 820.

### `set_mode`

`solution_view.set_mode(picker, mode, solution_path)`

Shows an open explorer in `mode`, as S would: the files picker calls it so an open explorer never shows the other view. Only when the explorer shows `solution_path` (in either mode) and isn't in `mode` already. An explorer whose folder had several solutions and none chosen takes the one chosen since, if any.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `mode` | `"file"\|"solution"` |  |
| `solution_path` | `string` |  |

Defined at line 1023.

### `ask_solution`

`solution_view.ask_solution(candidates, shown, on_choice)`

Asks which of `candidates` (solutions in one folder) to show, remembers the answer for the folder and passes it to `on_choice`. `shown`, the one shown now, is marked in the list. Cancelled: nothing is remembered or called. The explorer's gs and the files picker's switch both ask through here.

| Parameter | Type | Description |
| --- | --- | --- |
| `candidates` | `string[]` |  |
| `shown?` | `string` |  |
| `on_choice` | `fun(solution: string)` |  |

Defined at line 1040.

### `choose_solution`

`solution_view.choose_solution(picker)`

`gs`, and the first time a folder with several solutions is shown: asks which one, remembers it for the folder, and shows it in the solution view. Cancelled: nothing changes.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

Defined at line 1057.

### `toggle_mode`

`solution_view.toggle_mode(picker, item)`

`S`: switch between the file view and the solution view, the cursor on the same file when it is in both. In a folder with several solutions and none chosen yet, asks which one first.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `item?` | `snacks.picker.Item` |  |

Defined at line 1086.

### `actions`

`solution_view.actions(file_actions)`

The explorer's actions for `sources.explorer.actions`: each runs Snacks' own in file mode, ours in solution mode. Plus solution_toggle_mode, for the `S` key.

- Returns `table<string, fun(picker: snacks.Picker, item?: snacks.picker.Item, action: table)>`

Defined at line 1104.

### `config`

`solution_view.config(opts)`

The explorer's config hook: Snacks' own (it sets actions.confirm, among others), then our confirm over it.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts` | `snacks.picker.Config` |  |

- Returns `snacks.picker.Config`

Defined at line 1198.

## Internal functions

### `ensure_project_hl`

`ensure_project_hl()`

Defines SolutionViewProject, the project names' group: the explorer's folder colour, in bold. Copied from SnacksPickerDirectory (a link can't add bold) when the first row is drawn, not when this module loads: it loads while Snacks' options are built, before Snacks defines its groups. Made again after a colour scheme change.

Defined at line 31.

### `stamp`

`stamp(path)`

The solution file's modification time as a string, "-" when it is gone: M.state reads the solution again when it differs. Nanoseconds too, so a save within the same second still counts (utils/solution.lua has the same stamp).

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 78.

### `sorted`

`sorted(nodes)`

Children in Solution Explorer's order (RANK, then name). A copy: the nodes are the data layer's, cached and shared, and sorting them in place would reorder what solution.lua returns to every other caller. The id breaks ties, so two items of one name keep one order between refreshes and the cursor doesn't jump.

| Parameter | Type | Description |
| --- | --- | --- |
| `nodes` | `utils.solution.Node[]` |  |

- Returns `utils.solution.Node[]`

Defined at line 130.

### `children`

`children(node)`

A node's children, loading a project's items when it opens.

| Parameter | Type | Description |
| --- | --- | --- |
| `node` | `utils.solution.Node` |  |

- Returns `utils.solution.Node[]`

Defined at line 161.

### `marks`

`marks()`

The marks for one refresh: git's status looked up per file from what the repositories' last reads found, and the diagnostics gathered once (vim.diagnostic.get() walks every buffer, too slow to call per row).

- Returns `utils.solution_view.Marks`

Defined at line 538.

### `read_store`

`read_store()`

The state file, always with both tables: a missing file, a file from an older version without `solutions`, or one that doesn't parse all read as empty, so a damaged file costs the remembered choices, never the explorer.

- Returns `{ modes: table<string, "file"|"solution">, solutions: table<string, string> }`

Defined at line 562.

### `write_store`

`write_store(data)`

Writes the whole state file. Read, change and write happen in one call each time (remember_mode, remember_solution), so two Neovims don't lose each other's choices beyond the one being written.

| Parameter | Type | Description |
| --- | --- | --- |
| `data` | `{ modes: table, solutions: table }` |  |

Defined at line 579.

### `solution_mode`

`solution_mode(picker)`

Whether the picker shows the solution view. False for good once the guard tripped (M.broken), so every wrapper then falls through to Snacks' own code and the explorer works as Snacks made it.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

- Returns `boolean`

Defined at line 702.

### `main_file`

`main_file(picker)`

The file in the picker's main window, if it is a file on disk.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

- Returns `string?`

Defined at line 709.

### `cursor_to`

`cursor_to(picker, id)`

Puts the cursor on the row with this node id.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `id` | `string` |  |

Defined at line 725.

### `picker_solution`

`picker_solution(picker)`

The state of the solution the picker shows. Asserts, rather than returning nil: it is only called in solution mode, which needs a solution, so a nil here is a bug, and the guard around every caller turns it into the one warning instead of a half-drawn view.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |

- Returns `utils.solution_view.State`

Defined at line 739.

### `refresh`

`refresh(picker, id)`

Runs the finder again (the tree after a toggle, a reveal, a changed file) and puts the cursor back: on `id`'s row when given, else where it was.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `id?` | `string` | row to put the cursor on after the refresh; default: keep it where it is |

Defined at line 876.

### `solution_actions.confirm`

`solution_actions.confirm(picker, item, action)`

\<CR> and l: open a file in the main window, or open and close a node.

Defined at line 891.

### `solution_actions.explorer_close`

`solution_actions.explorer_close(picker, item)`

h: close the node, or the one holding the row, and go to it.

Defined at line 917.

### `solution_actions.explorer_close_all`

`solution_actions.explorer_close_all(picker)`

Z: close everything below the solution.

Defined at line 927.

### `solution_actions.explorer_update`

`solution_actions.explorer_update(picker)`

u: read the solution again (M.state does when the file changed) and redraw.

Defined at line 933.

### `refuse_when_broken`

`refuse_when_broken()`

True, with a note, when the guard has turned the solution view off for the session: S and gs say why nothing happens instead of failing silently or tripping the guard again.

- Returns `boolean`

Defined at line 978.

### `show`

`show(picker, mode, target)`

Shows the picker in `mode`, remembered for its solution: the file view with the cursor on `target`, or the solution view with `target` (else the main window's file) revealed and the cursor on it.

| Parameter | Type | Description |
| --- | --- | --- |
| `picker` | `snacks.Picker` |  |
| `mode` | `"file"\|"solution"` |  |
| `target?` | `string` |  |

Defined at line 990.

### `refresh_open`

`refresh_open()`

Redraws every open explorer in solution mode, its cursor kept.

Defined at line 1139.

## Settings and values

### `icons`

Icons for the rows that have no file icon of their own. Folders and filters use the explorer's folder icons, files their file type's.

Defined at line 17.

### `project_suffix`

After a project's name, dimmed; "" for none.

Default: `" (Project)"`

Defined at line 24.

### `load_slice_ms`

Milliseconds of project reading per slice in M.load_all, between which the editor runs.

Default: `10`

Defined at line 238.

### `git_ttl`

Seconds before a repository's status is read again without a reason (a save, focus coming back, u).

Default: `30`

Defined at line 411.

### `store_file`

Kept across sessions: the mode each solution was last shown in (`modes`, by the solution's path), and the solution chosen for a folder that holds several (`solutions`, by the folder's path). Lower-case keys.

Defined at line 557.

### `broken`

Set once a guarded call failed: the solution view stays off for the session, the explorer works as Snacks made it.

Default: `false`

Defined at line 673.

## Types

### `utils.solution_view`

Defined at line 13.

### `utils.solution_view.State`

| Field | Type | Description |
| --- | --- | --- |
| `path` | `string` | the solution (or project) file |
| `root` | `utils.solution.Node` |  |
| `stamp` | `string` | the solution file's mtime when `root` was read |
| `open` | `table<string, boolean>` | node ids; the solution is open unless closed |
| `spelling` | `table<string, string>` | a revealed path's own spelling, by its lower case: the row's `file` uses it, |

Defined at line 59.

### `utils.solution_view.Row:`

| Field | Type | Description |
| --- | --- | --- |
| `id` | `string` | the node's |
| `node` | `utils.solution.Node` |  |
| `kind` | `utils.solution.Kind` |  |
| `text` | `string` | what search matches: the node's name |
| `file?` | `string` | the node's path: files, projects and the solution |
| `dir` | `boolean` | a row that holds others (or could, as an empty filter) |
| `open` | `boolean` |  |
| `parent?` | `utils.solution_view.Row` |  |
| `last` | `boolean` | the last of its siblings |
| `missing?` | `boolean` | a file the project lists that isn't on disk |
| `warning?` | `string` | a file whose path couldn't be worked out |
| `sort` | `string` | the row's place, for the picker's sort when nothing is typed |

Defined at line 73.

### `utils.solution_view.Marks`

| Field | Type | Description |
| --- | --- | --- |
| `status` | `fun(path: string): string?` | git's two-letter status for a lower-case path ("!!" = ignored) |
| `severity` | `table<string, integer>` | the worst diagnostic severity by lower-case path |

Defined at line 171.

### `utils.solution_view.Git`

| Field | Type | Description |
| --- | --- | --- |
| `files` | `table<string, string>` | status by lower-case path |
| `dirs` | `{ prefix: string, status: string }[]` | a folder's status for everything under it (untracked, ignored) |
| `last` | `integer` | os.time() of the last read |
| `running?` | `boolean` |  |
| `dirty?` | `boolean` | read again on the next refresh, whatever its age |

Defined at line 419.

### `utils.solution_view.PickerState`

| Field | Type | Description |
| --- | --- | --- |
| `cwd` | `string` |  |
| `candidates` | `string[]` | the solutions in the nearest folder at or above cwd that has any |
| `solution?` | `string` | the one shown in solution mode; nil while several wait for a choice |
| `mode` | `"file"\|"solution"` |  |
| `asked?` | `boolean` | the choice was offered once for this cwd (cancelling it is not asked again until S or gs) |

Defined at line 637.
