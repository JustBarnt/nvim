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

Defined at line 47.

### `render`

`statusline.render()`

Defined at line 345.

### `setup`

`statusline.setup()`

Defined at line 372.

## Internal functions

### `get_hl`

`get_hl(group)`

| Parameter | Type | Description |
| --- | --- | --- |
| `group` | `string` |  |

- Returns `vim.api.keyset.get_hl_info`

Defined at line 84.

### `set_highlights`

`set_highlights()`

Defined at line 98.

### `current_mode`

`current_mode()`

- Returns `string`: name
- Returns `string`: family

Defined at line 142.

### `icon`

`icon(icon)`

| Parameter | Type | Description |
| --- | --- | --- |
| `icon` | `CustomIcon` |  |

- Returns `StatuslineSegment`

Defined at line 152.

### `components.mode`

`components.mode()`

Defined at line 166.

### `components.branch`

`components.branch()`

Defined at line 171.

### `components.file`

`components.file()`

Defined at line 187.

### `components.macro`

`components.macro()`

Defined at line 199.

### `components.dap`

`components.dap()`

Defined at line 207.

### `components.lsp_progress`

`components.lsp_progress()`

Defined at line 218.

### `components.diagnostics`

`components.diagnostics()`

Defined at line 229.

### `components.selection`

`components.selection()`

Defined at line 245.

### `components.wordcount`

`components.wordcount()`

Defined at line 255.

### `components.format`

`components.format()`

Shown only when unusual: anything but unix line endings in utf-8 without a BOM.

Defined at line 270.

### `components.indent`

`components.indent()`

Defined at line 289.

### `components.lsp_clients`

`components.lsp_clients()`

Defined at line 295.

### `components.npp`

`components.npp()`

The cursor's Notepad++ line in a log whose line numbers differ from Notepad++'s (lua/utils/npp.lua).

Defined at line 306.

### `components.position`

`components.position()`

Defined at line 311.

### `components.clock`

`components.clock()`

Defined at line 317.

### `serialize`

`serialize(segments)`

| Parameter | Type | Description |
| --- | --- | --- |
| `segments` | `StatuslineSegment[]` |  |

- Returns `string`

Defined at line 330.

### `width`

`width(str)`

Display width of a statusline string: highlight codes count 0, icons and wide characters their real width.

| Parameter | Type | Description |
| --- | --- | --- |
| `str` | `string` |  |

- Returns `integer`

Defined at line 341.

## Settings and values

### `layout`

Left to right in each section. { name, score }: when the line does not fit, the lowest score drops first. Scores leave gaps, so a new component slots in between without renumbering.

Defined at line 13.

### `components`

Default: `components`

Defined at line 322.

## Types

### `utils.statusline`

Defined at line 9.

### `StatuslineSegment`

| Field | Type | Description |
| --- | --- | --- |
| `text` | `string` | plain text; % is escaped when the line is built |
| `hl?` | `string` | highlight group, default StatusLine |

Defined at line 32.

### `StatuslineItem`

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` |  |
| `score` | `integer` |  |
| `width` | `integer` | display width, 0 when the component shows nothing |

Defined at line 41.
