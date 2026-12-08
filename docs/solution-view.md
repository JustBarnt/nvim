# Solution view

The solution view shows a Visual Studio solution in the explorer as Solution Explorer does: solution folders,
projects, filters and files, in Visual Studio's order. Use it in a C++ or C# repository when the projects' structure
says more than the folders on disk; `S` switches to the file view and back at any time.

The view is in the terminal only: in VSNeo, `<leader>e` opens Visual Studio's own Solution Explorer. It reads the
solution and project files as text, never runs MSBuild and never changes a file.

Code: [`utils.solution_view`](api/solution_view.md) (the view, in `lua/utils/solution_view.lua`),
[`utils.solution`](api/solution.md) (reading solutions and projects, in `lua/utils/solution.lua`), and the explorer's
entry in `lua/plugins/ui/snacks.lua`.

## Opening

`<leader>e` opens the explorer. It looks for solutions from Neovim's working directory:

1. The nearest folder at or above the working directory that holds a `.sln` or `.slnx`. All of that folder's
   solutions are candidates.
2. When no folder holds one, the nearest folder at or above the working directory that holds `.vcxproj` files. A
   project file shows as a solution of one project, as Visual Studio opens it.

The explorer then opens in one of these views:

1. No solution found: the file view.
2. One solution, or one chosen for its folder before: the view that solution was last shown in, and the solution view
   the first time.
3. Several solutions and none chosen: the file view, and about a second later the explorer asks which solution to
   show. Cancelling keeps the file view; `S` or `gs` asks again.

## Keys

These keys work in the explorer's list. In the file view they do what Snacks' explorer does.

| Key | In the solution view |
| --- | --- |
| `S` | Switch between the file view and the solution view. The cursor stays on the same file when it is in both |
| `gs` | Choose another solution, when the folder holds several |
| `<CR>`, `l` | Open a file in the main window, or open and close a solution folder, project or filter |
| `h` | Close the node, or the node that holds the row, and move the cursor to it |
| `Z` | Close everything below the solution |
| `u` | Read the solution and git's status again |
| `o` | Open the row's file with its Windows application |
| `y` | Copy the row's path |
| `/` | Move to the search input and back |

The keys that change files (`a`, `A`, `d`, `r`, `c`, `m`, `p`) and the explorer's jumps and moves (`]g`, `[g`, `]d`,
`[d`, `]w`, `[w`, `]e`, `[e`, `<BS>`, `.`) aren't in the solution view yet: they show a note and do nothing.

## What it shows

The solution is open when the view starts; everything below it starts closed, as in Visual Studio. Each level lists
solution folders, filters and folders first, then projects, then files, each by name, ignoring case.

| Row | Shown as |
| --- | --- |
| Solution | Its file's icon and name |
| Solution folder | A folder, with its projects and solution items inside |
| Project | One project icon, coloured as the language's files, the name in bold and ` (Project)` dimmed |
| Filter (C++), folder (C#) | A folder |
| File | Its icon, git status and diagnostics, as in the file view; dimmed when git ignores it |

Only file rows carry git status and diagnostics. A closed project, filter or solution folder shows none for the files
inside it, where a closed folder in the file view does.

What a project holds depends on its type:

- **C++ (`.vcxproj`)**: the filters of its `.vcxproj.filters`. A project without one gets Visual Studio's default
  filters, Source Files, Header Files and Resource Files, sorted by extension; Visual Studio itself shows such a
  project flat.
- **C#, VB and F#, SDK style**: every file in the project's folder, as the SDK's default globs include them: no `bin`
  or `obj` at the top, no dot folders, no `.user` or solution files. Items from outside the folder show at their
  `Link`, else at the top. The scan stops after 10,000 files and says so in the tree.
- **C#, VB and F#, old style**: the files the project lists, in their folders. As with SDK projects, a file shows
  at its `Link`, else at its path inside the project's folder, else at the top.
- **Other project types**: nothing below the project.

Item paths may use properties. The view fills in MSBuild's well-known ones (`$(ProjectDir)`, `$(SolutionDir)`,
`$(ProjectName)`, `$(MSBuildProjectDirectory)`, `$(MSBuildThisFileDirectory)`, `$(MSBuildProjectName)`,
`$(MSBuildProjectFile)`) and the project's own, from property groups without a `Condition`. A value set per
configuration isn't known here.

Some rows carry a note:

- `(not on disk)`, in red: the project lists the file, but it doesn't exist. Shown in the tree, not in search
  results: a search skips the check so it starts quickly.
- A warning after the name: the file's path couldn't be worked out, because of a property the project doesn't define,
  a wildcard, or an item list such as `@(...)`. The row has no file to open.

A file listed twice in one project shows once. A file in two projects shows under each.

## Following the current file

When the main window shows another file, the view opens the way to it (its solution folders, project and filters) and
puts the cursor on it, as the file view does. Closing a node with `h` keeps it closed until the main window changes
file again. A file that no project lists leaves the tree as it is.

## Search

Type in the explorer's input (`/` from the list) to search names across the whole solution, as if every node were
open. A match keeps its parents, so the tree shows where it is. `<CR>` on a match ends the search and shows the row in
the tree, its parents opened.

The view reads a project's files when the project is first opened. A search reads the rest in the background, about
10 ms at a time so typing stays smooth, and updates the matches when they are all in.

## Staying current

The view redraws after a save, when Neovim gets the focus back and when diagnostics change: once, 200 ms after the
last of them, so a burst (`:wa`, diagnostics while typing) is one redraw. It waits while you are in insert mode and
redraws when you leave it. A redraw reads again what changed:

- The solution file, when its modification time changed. Open nodes stay open.
- A project file and its `.vcxproj.filters`, when they changed.
- An SDK project's folder, every time, since its files are the folder's.

Git's status is read in the background, per repository, with the same `git status` arguments as Snacks' explorer. It
is read again after a save inside the repository, when Neovim gets the focus back, on `u`, and on any redraw once it is
30 seconds old. Files outside the working directory get their marks too, which the file view can't give them.

## Finding files and text

`<leader>ff` (files), `g/` (grep) and `<leader>sw` (grep for the word under the cursor) work in the same two views. In
the **solution view** they cover every file in the solution, as Visual Studio's Go to File and Find in Files do,
wherever the files are on disk; in the **folder view** they are Snacks' files, grep and grep_word pickers in Neovim's
working directory. Use the solution view when the working directory holds only the solution (as `wxWidgets\build\msw`
does) or when the solution reaches outside it.

Each picker opens in the view last used for the solution, found as the explorer finds it:

1. No solution: the folder view.
2. Several solutions and none chosen: the folder view. The switch key asks which solution, as `gs` does.
3. One solution, or one chosen for its folder: the view last used for it, and the solution view the first time.

| Key | What it does |
| --- | --- |
| `<A-s>` (input), `S` (normal mode) | Switch to the other view, keeping the text typed so far (grep word keeps its word) |
| `<CR>`, `<C-v>`, `<C-s>` | Open the file, in a vertical or a horizontal split, as in Snacks' pickers |

The three pickers and the explorer share one view per solution: a switch in any of them is the view the others open
in next, and an explorer that is open changes view with the picker.

Projects are read in the background when a picker opens, and the title counts them until all are read:
`Files (solution: wx_vc17.sln)  Loading 42/130 projects`. Projects the explorer has read already count as read.

### Files

- Each file shows once, drawn as in the folder view, followed by the projects that hold it, dimmed. The list fills in
  as projects load.
- Typing matches the file's path relative to the solution's folder, `../` included for files above it (from
  `build\msw`, wxWidgets' `src/common/string.cpp` is `../../src/common/string.cpp`), and the projects, so
  `base string` finds it in the `base` project.
- Solution items show without a project. Files whose path couldn't be worked out (a property the project doesn't
  define, a wildcard) are left out, and so are files on disk that the solution doesn't list.

### Grep

- Grep searches the files the solution lists, and only those: a match in a file beside them that no project lists
  doesn't show. A listed file is searched even when git ignores it, as a generated header can be.
- The search starts once every project is read, so it runs once; until then the list is empty.
- `<leader>sw` searches the word as a whole word and as fixed text, as Snacks' grep_word does.
- Rows are Snacks' grep rows: file, line and the matching text, without project names.

Grep gives `rg` the folders that hold the solution's files rather than the files themselves: the files of a large
solution don't fit on a Windows command line (wx_vc17's would take 157,840 characters, its 50 folders 3,576). When even
the folders don't fit, grep searches the folder that holds them all, which is slower, and the title says so:
`Grep (solution: big.sln)  Whole tree: …\src, too many folders to list`. Folders on several drives have no such
folder; grep then searches the folders that fit, and the title says `Searching 120 of 400 folders`.

### Project names

The project names in the files picker are a setting of its Snacks source, in `lua/plugins/ui/snacks.lua`:

```lua
picker = { sources = { solution_files = { show_project = false } } }
```

Code: [`utils.solution_files`](api/solution_files.md), in `lua/utils/solution_files.lua`.

## What it remembers

Across sessions, in `solution-view.json` in Neovim's state folder:

- The view each solution was last shown in, written on every switch: `S` and `gs` in the explorer, `<A-s>` and `S` in
  the pickers.
- The solution chosen for each folder that holds several, kept until the next `gs`. It is kept by the solution's
  folder, not the working directory, so starting Neovim in a subfolder finds the same choice.

A missing or damaged file reads as empty: the choices are lost, the explorer still works. To look at it:

```vim
:execute 'edit' stdpath('state') .. '/solution-view.json'
```

Open and closed nodes are kept for the session only.

## Settings

Values on the two modules, set from Lua before the explorer opens, or with `:lua` for one session.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.solution_view.icons.project` | nf-cod-project | The icon before every project |
| `utils.solution_view.project_suffix` | `" (Project)"` | Dimmed text after a project's name; `""` for none |
| `utils.solution_view.git_ttl` | `30` | Seconds before git's status is read again on a redraw |
| `utils.solution_view.load_slice_ms` | `10` | Milliseconds of project reading at a time during a search |
| `utils.solution_files.refresh_ms` | `300` | Milliseconds between `<leader>ff` list refreshes while projects load |
| `utils.solution_files.max_args` | `30000` | Characters of folders grep passes to `rg` before it searches the whole tree |
| `utils.solution_view.store_file` | `solution-view.json` in `stdpath("state")` | Where the view's choices are kept |
| `utils.solution.default_filters` | Visual Studio's three | Filters for a `.vcxproj` without a `.vcxproj.filters` |
| `utils.solution.max_scan` | `10000` | Files an SDK project's folder scan lists before it stops |

```lua
local view = require("utils.solution_view")
view.project_suffix = ""
view.git_ttl = 60
```

## Snacks updates

The solution view runs inside Snacks' explorer: its finder, formatter and actions replace Snacks' own in the solution
view, and they use parts of Snacks that aren't its public API (listed at the top of the mode switch in
`lua/utils/solution_view.lua`). A Snacks update can change them.

Every step the solution view takes runs behind a guard. When one fails:

1. A warning names the step and the error, and points at snacks.nvim's changelog and `lua/snacks/explorer/`.
2. The explorer stays in the file view for the rest of the session, working as Snacks made it.
3. `S` and `gs` say the solution view is off, instead of failing again.

After a Snacks update, the test "Snacks internals the solution view uses" names any internal that moved:

```pwsh
pwsh scripts/check.ps1 -File solution_view -Filter "Snacks internals"
```

## Not in this version

- Changing projects: adding, renaming, moving and deleting files.
- Building from the view.
- Visual Studio's Show All Files.
- References, dependencies and analyzers under a project.
- Items that depend on a configuration: every item is listed, whatever its `Condition`.
- A folder with only `.csproj` files and no solution isn't found; open its solution instead.
