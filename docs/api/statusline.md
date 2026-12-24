# `utils.statusline`

The statusline (terminal only: VSNeo would draw it inside Visual Studio). Set in lua/user/options.lua.

To change it, edit M.layout: where each component sits, and its score. When the line is wider than the screen, the lowest score drops first, and on a tie the one further right. A component is a function in `components` returning segments, or nil when it has nothing to show.

Source: `lua/utils/statusline.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `fit`

`statusline.fit(items, available)`

Which components to show when they must fit in `available` columns. Pure: takes widths, returns names. Items are in screen order, left to right. Shown components are separated by one space.

| Parameter | Type | Description |
| --- | --- | --- |
| `items` | `StatuslineItem[]` |  |
| `available` | `integer` |  |

- Returns `table<string, boolean>`: shown

Defined at line 49.

### `render`

`statusline.render()`

The whole line, as 'statusline' evaluates it: every component built and measured, M.fit choosing what fits the window's width by score, then the sections joined with %= between them. A component that errors shows nothing (pcall), so one broken component never takes the statusline down.

Defined at line 408.

### `setup`

`statusline.setup()`

Highlights, and the redraws Neovim doesn't do on its own: after git signs update, when a macro starts or stops, and on LSP progress. Terminal only; lua/user/options.lua points 'statusline' at M.render.

Defined at line 437.

## Internal functions

### `get_hl`

`get_hl(group)`

A highlight group's resolved colours, links followed. The statusline's colours are taken from the theme's own groups (LineNr, Diagnostic\*, diff\*), so it matches whatever colour scheme is loaded instead of hard-coding one.

| Parameter | Type | Description |
| --- | --- | --- |
| `group` | `string` |  |

- Returns `vim.api.keyset.get_hl_info`

Defined at line 88.

### `set_highlights`

`set_highlights()`

Defines the StatusLine\* groups from the current theme. The mode block inverts StatusLine (its background as the text colour) over the mode family's colour, so it reads as a solid tab. Run at setup and again on ColorScheme, since every colour comes from the scheme loaded at the time.

Defined at line 105.

### `current_mode`

`current_mode()`

The current mode's label and family (Normal, Insert, Visual...), from the `modes` table. Modes Neovim adds later show as UNKNOWN in the neutral colour rather than breaking the line.

- Returns `string`: name
- Returns `string`: family

Defined at line 151.

### `icon`

`icon(icon)`

A segment for an icon from utils.statusline-icons, in the icon's own highlight group.

| Parameter | Type | Description |
| --- | --- | --- |
| `icon` | `CustomIcon` |  |

- Returns `StatuslineSegment`

Defined at line 162.

### `components.mode`

`components.mode()`

The mode block on the left, coloured by its family (StatusLineMode\<family>).

Defined at line 177.

### `components.branch`

`components.branch()`

The branch and the buffer's added, changed and removed counts, from buffer variables: gitsigns' in a git repository, else svn-signs.nvim's branch and mini.diff's summary (:h svnsigns-variables). No call of its own, and nothing outside a repository or working copy. A count of 0 is left out.

Defined at line 185.

### `components.file`

`components.file()`

The file's path relative to the cwd (~ for home), [+] when modified and [RO] when it can't be changed.

Defined at line 206.

### `components.macro`

`components.macro()`

The register while a macro records, in the error colour: easy to forget otherwise. RecordingEnter and RecordingLeave redraw the line (see setup), so it shows and goes the moment recording starts and stops.

Defined at line 220.

### `components.dap`

`components.dap()`

The debug session's status while one runs. Only when nvim-dap is already loaded: requiring it here would load the debugger on the first redraw of every session.

Defined at line 230.

### `components.lsp_progress`

`components.lsp_progress()`

A language server's current progress title (indexing, loading the workspace), from the LspProgress autocmd in setup. Hidden in insert mode.

Defined at line 243.

### `components.diagnostics`

`components.diagnostics()`

The buffer's error and warning counts. Hints and information are left out, to keep the line to what needs attention.

Defined at line 256.

### `components.selection`

`components.selection()`

In visual mode, the lines and characters selected; nothing otherwise.

Defined at line 273.

### `components.wordcount`

`components.wordcount()`

The word count, in Markdown only, cached per buffer by changedtick: wordcount() walks the whole buffer, and the statusline redraws on every cursor move.

Defined at line 285.

### `components.format`

`components.format()`

Shown only when unusual: anything but unix line endings in utf-8 without a BOM.

Defined at line 300.

### `components.indent`

`components.indent()`

Spaces or tabs and their width, so a file indented differently from the usual shows it at a glance.

Defined at line 320.

### `components.lsp_clients`

`components.lsp_clients()`

The language servers attached to the buffer, by name.

Defined at line 327.

### `components.build`

`components.build()`

What a build of the buffer uses. C and C++: the Configuration|Platform :VcxprojDatabase built clangd's database with (lua/utils/vcxproj.lua); a click picks another. C#: easy-dotnet's active project and launch profile, from its server's activeProject/changed notification: server 3.4 sends it once a run or debug sets the startup project, and again at each start (3.0 never did). Empty until then. easy-dotnet keeps no build configuration (Debug or Release is an argument to each command) and has no call to switch the project, so that one has no click.

Defined at line 342.

### `components.npp`

`components.npp()`

The cursor's Notepad++ line in a log whose line numbers differ from Notepad++'s (npp-lines.nvim). Nothing on a machine without the plugin.

Defined at line 355.

### `components.position`

`components.position()`

Where the cursor is: TOP, BOT or a percentage, then line:column. The column is the screen column (virtcol), so a tab or a wide character counts as wide as it looks.

Defined at line 363.

### `components.clock`

`components.clock()`

The time, in the mode's colour so the right end matches the mode block on the left.

Defined at line 370.

### `serialize`

`serialize(segments)`

Segments as a statusline string: each in its highlight group (%#Group#), with % doubled so text such as `100%` isn't read as a statusline item, and the default group restored at the end. A segment with `click` is wrapped in %@...@ and %X, so a click on it calls that function.

| Parameter | Type | Description |
| --- | --- | --- |
| `segments` | `StatuslineSegment[]` |  |

- Returns `string`

Defined at line 386.

### `width`

`width(str)`

Display width of a statusline string: highlight codes count 0, icons and wide characters their real width.

| Parameter | Type | Description |
| --- | --- | --- |
| `str` | `string` |  |

- Returns `integer`

Defined at line 401.

## Settings and values

### `layout`

Left to right in each section. { name, score }: when the line does not fit, the lowest score drops first. Scores leave gaps, so a new component slots in between without renumbering.

Defined at line 13.

### `components`

Default: `components`

Defined at line 375.

## Types

### `utils.statusline`

Defined at line 9.

### `StatuslineSegment`

| Field | Type | Description |
| --- | --- | --- |
| `text` | `string` | plain text; % is escaped when the line is built |
| `hl?` | `string` | highlight group, default StatusLine |
| `click?` | `string` | function a mouse click on the text calls (%@...@): a Vim function or v:lua.\<expr> |

Defined at line 34.

### `StatuslineItem`

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |
| `score` | `integer` |  |
| `width` | `integer` | display width, 0 when the component shows nothing |

Defined at line 43.
