# `utils.solution`

Visual Studio solutions as a tree: the solution, its solution folders, its projects and its solution items, read from the .sln or .slnx as text (no MSBuild). The solution view's data layer (lua/utils/solution_view.lua) and the project list of :VcxprojDatabase (lua/utils/vcxproj.lua) both come from here. Spec: https://claude.ai/artifact/KskXq75AZbnvY6CSo1yyoo

Source: `lua/utils/solution.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `read`

`solution.read(path)`

The tree of a solution (.sln, .slnx), or of a project file (any \*proj) opened on its own: a solution of one project, as Visual Studio opens it.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `utils.solution.Node?`: root
- Returns `string?`: err

Defined at line 209.

### `walk`

`solution.walk(root)`

Every node of a tree, depth first, in order, the root included.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `utils.solution.Node` |  |

- Returns `fun(): utils.solution.Node?`

Defined at line 235.

### `projects`

`solution.projects(path)`

The projects of a solution, in the order the tree shows them. Empty when it can't be read.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `utils.solution.Node[]`

Defined at line 250.

### `may_contain`

`solution.may_contain(project, path)`

Whether a project could hold a file named `name`: its project file (or .filters) mentions the name, or, for an SDK project whose files are its folder's, the file is under that folder. A cheap test before M.items, so finding the current file's project reads only the likely ones; a wildcard item outside an SDK project's folder is missed.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |
| `path` | `string` | absolute, normalized |

- Returns `boolean`

Defined at line 626.

### `items`

`solution.items(project)`

What a project holds, as Solution Explorer shows it: filters and files for a .vcxproj, folders and files for a C#, VB or F# project, nothing for other types. Read when the view opens a project, cached while the project file (and its .filters) are unchanged. An SDK project's folder is scanned every time: its files are the folder's.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |

- Returns `utils.solution.Node[]`

Defined at line 664.

## Internal functions

### `read` (line 33)

`read(path)`

A solution or project file's text, ready for the patterns below: binary mode, so the \r of CRLF stays for the line patterns to handle rather than io changing it; nil when it can't be opened.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string?`

Defined at line 33.

### `ext`

`ext(path)`

A path's extension in lower case ("vcxproj"), "" without one. Lower case because Windows paths ignore case and projects are written either way (App.VCXPROJ turns up in old solutions).

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 48.

### `resolve`

`resolve(dir, rel)`

A path from a solution, relative to its folder and written with backslashes, made absolute and normalized.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |
| `rel` | `string` |  |

- Returns `string`

Defined at line 56.

### `unescape`

`unescape(text)`

XML's five predefined entities decoded (&amp; and the rest). A full XML parser would be overkill for reading paths out of attributes, and these are the only escapes Visual Studio writes into them (R&D becomes R&amp;D).

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |

- Returns `string`

Defined at line 68.

### `attr`

`attr(attrs, name)`

An attribute's value from a tag's attribute text, entities decoded.

| Parameter | Type | Description |
| --- | --- | --- |
| `attrs` | `string` |  |
| `name` | `string` |  |

- Returns `string?`

Defined at line 79.

### `project_node`

`project_node(path, solution)`

A project's node. Its id is its path in lower case: stable between reads (the view keeps open state by id) and the same whichever case a solution spells it in. The solution's path rides along for $(SolutionDir) in its items.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |
| `solution` | `string` |  |

- Returns `utils.solution.Node`

Defined at line 89.

### `file_node`

`file_node(path)`

A solution item's node (a file under a solution folder, as README.md in "Solution Items"). Project files get their nodes from add_file, whose ids include the project, since one file can belong to two projects.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `utils.solution.Node`

Defined at line 105.

### `read_sln`

`read_sln(root, text, dir)`

A .sln: Project(...) lines in order, solution items inside folders, then NestedProjects moves children under their folders. Whatever names a missing parent stays at the top, as Visual Studio shows it.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `utils.solution.Node` |  |
| `text` | `string` |  |
| `dir` | `string` |  |

Defined at line 114.

### `read_slnx`

`read_slnx(root, text, dir)`

A .slnx: \<Folder Name="/a/b/"> holds its \<Project> and \<File> items; the name is the folder's path, so "/a/b/" sits in "/a/", which exists even when only its subfolders are written.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `utils.solution.Node` |  |
| `text` | `string` |  |
| `dir` | `string` |  |

Defined at line 163.

### `read_items`

`read_items(text)`

The file items of a project or filters file: elements directly inside an \<ItemGroup> with an Include. Include lists (a;b) come back one item each.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |

- Returns `utils.solution.Item[]`

Defined at line 322.

### `read_filters`

`read_filters(text)`

The \<Filter Include="a\b"> list of a .vcxproj.filters, in order.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |

- Returns `string[]`

Defined at line 359.

### `properties`

`properties(project, text)`

Properties for $(Name): MSBuild's well-known ones, then the project's own from PropertyGroups without a Condition (a configuration's values can't be chosen here). Later definitions win, as in MSBuild.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |
| `text` | `string` |  |

- Returns `table<string, string>`

Defined at line 377.

### `expand`

`expand(include, props)`

An Include with its $(Name) properties filled in, until none is left or a pass changes nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `include` | `string` |  |
| `props` | `table<string, string>` |  |

- Returns `string`: expanded
- Returns `string?`: warning

Defined at line 405.

### `container`

`container(project, containers, kind, path)`

Adds nodes for `display` under `parent`, making the filter or dir nodes on the way.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |
| `containers` | `table<string, utils.solution.Node>` | by lower-case display path |
| `kind` | `"filter"\|"dir"` |  |
| `path` | `string` | "a/b", the container's display path |

- Returns `utils.solution.Node`

Defined at line 439.

### `add_file`

`add_file(project, seen, parent, file)`

Adds a file's node under `parent`, once per project. The id includes the project's, so a file in two projects has a node in each, opened and closed apart; a file with no resolvable path is keyed by the text shown.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |
| `seen` | `table<string, boolean>` |  |
| `parent` | `utils.solution.Node` |  |
| `file` | `utils.solution.Placed` |  |

Defined at line 461.

### `stamp`

`stamp(path)`

A file's modification time as a string, "-" when it doesn't exist, for the caches to compare. Seconds and nanoseconds: a project saved twice within one second (a script, a test) must still read as changed.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 482.

### `vcxproj_items`

`vcxproj_items(project, text)`

A .vcxproj: its filters from .vcxproj.filters, else the default filters by extension.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |
| `text` | `string` |  |

- Returns `utils.solution.Node[]`

Defined at line 494.

### `dotnet_items`

`dotnet_items(project, text)`

A C#, VB or F# project: an SDK project's folder (its default globs), plus items from outside it; an old-style project's items. Each file shows at its Link, else at its path inside the project's folder, else at the top.

| Parameter | Type | Description |
| --- | --- | --- |
| `project` | `utils.solution.Node` |  |
| `text` | `string` |  |

- Returns `utils.solution.Node[]`

Defined at line 547.

## Settings and values

### `default_filters`

Filters for a .vcxproj without a .vcxproj.filters: the ones, and the extension lists, Visual Studio writes into a new project's .filters. Visual Studio itself shows such a project flat; the defaults are Brent's choice (spec, Data).

Defined at line 293.

### `max_scan`

A runaway scan (a project at a drive's root, a node_modules) stops here, with a note in the tree.

Default: `10000`

Defined at line 310.

## Types

### `utils.solution`

Defined at line 7.

### `utils.solution.Kind`

One of: `"solution"|"folder"|"project"|"filter"|"dir"|"file"`.

Defined at line 11.

### `utils.solution.ProjectType`

One of: `"cpp"|"csharp"|"vb"|"fsharp"|"other"`.

Defined at line 11.

### `utils.solution.Node`

| Field | Type | Description |
| --- | --- | --- |
| `kind` | `utils.solution.Kind` | folder = solution folder; filter = a .vcxproj filter; dir = a C# project's folder |
| `id` | `string` | unique in its solution, stable between reads: the open/closed state of the view is kept by it |
| `name` | `string` |  |
| `path?` | `string` | absolute, normalized: the solution, a project, a file; nil for a file whose path is unresolved |
| `type?` | `utils.solution.ProjectType` | projects only |
| `solution?` | `string` | projects only: the solution's path, for $(SolutionDir) |
| `warning?` | `string` | why a file's path couldn't be resolved: a macro, a wildcard or an item list |
| `children` | `utils.solution.Node[]` | in the file's order; a project's come from M.items |

Defined at line 21.

### `utils.solution.Item`

| Field | Type | Description |
| --- | --- | --- |
| `tag` | `string` | ClCompile, Compile, None, ... |
| `include` | `string` | as written |
| `filter?` | `string` | the \<Filter> child (.vcxproj.filters) |
| `link?` | `string` | the Link attribute or \<Link> child (C#) |

Defined at line 317.

### `utils.solution.Placed`

| Field | Type | Description |
| --- | --- | --- |
| `display` | `string` | where the file shows, relative, with / (a filter path for .vcxproj, a folder path for C#) |
| `path?` | `string` |  |
| `warning?` | `string` |  |

Defined at line 432.
