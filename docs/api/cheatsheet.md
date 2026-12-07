# `utils.cheatsheet`

The keymap cheat sheet on \<leader>sk: a float of cards, one per which-key group, read live from the mappings. The pure parts (collect, group, filter, layout) take tables and return tables, so the tests check them without a window; open, close and toggle draw them.

Source: `lua/utils/cheatsheet.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `collect`

`cheatsheet.collect(maps, opts)`

Mappings in, rows out. A mapping with no description, or a \<Plug> or \<SNR> one, is left out. A key mapped with the same description in several modes is one row. A global mapping hidden by a buffer mapping of the same lhs in the same mode is left out, since in this buffer the key does what the buffer's mapping says.

| Parameter | Type | Description |
| --- | --- | --- |
| `maps` | `{ mode: string, lhs: string, lhsraw?: string, desc?: string, buffer?: integer }[]` | nvim_get_keymap()'s entries, `mode` set to the mode they were read for, `buffer` non-zero for buffer mappings |
| `opts?` | `{ leader?: string, localleader?: string }` | keytrans() of each leader |

- Returns `CheatsheetRow[]`

Defined at line 57.

### `group`

`cheatsheet.group(rows, groups)`

Rows into cards: "This buffer" first with the buffer's own keys, then a card per group in the groups' order, each key on the longest group prefix it starts with, then "Other". Empty cards are left out.

| Parameter | Type | Description |
| --- | --- | --- |
| `rows` | `CheatsheetRow[]` |  |
| `groups` | `{ [1]: string, group: string }[]` | Utils.ui.key_groups |

- Returns `CheatsheetCard[]`

Defined at line 117.

### `filter`

`cheatsheet.filter(cards, text)`

The cards with only the rows whose key or description contains `text`, ignoring case. A card left empty is dropped; an empty or nil `text` keeps everything.

| Parameter | Type | Description |
| --- | --- | --- |
| `cards` | `CheatsheetCard[]` |  |
| `text?` | `string` |  |

- Returns `CheatsheetCard[]`

Defined at line 153.

### `height`

`cheatsheet.height(card)`

A card's height in lines: its header, its rows, and one blank line under it.

| Parameter | Type | Description |
| --- | --- | --- |
| `card` | `CheatsheetCard` |  |

- Returns `integer`

Defined at line 173.

### `layout`

`cheatsheet.layout(cards, width, opts)`

Where each card goes in `width` columns of screen: as many card columns as fit, each card into the shortest column so far (the leftmost on a tie), in card order, so the columns stay even. Like the statusline's fit, this takes sizes and returns positions, and draws nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `cards` | `CheatsheetCard[]` |  |
| `width` | `integer` |  |
| `opts?` | `{ card_width?: integer, gap?: integer }` |  |

- Returns `CheatsheetPlacement[]`: placements
- Returns `integer`: columns
- Returns `integer`: height

Defined at line 184.

### `cards`

`cheatsheet.cards(buf)`

The cards for buffer `buf`: every mode's global mappings and the buffer's own, grouped by Utils.ui.key_groups.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `CheatsheetCard[]`

Defined at line 387.

### `is_open`

`cheatsheet.is_open()`

True while the cheat sheet is open.

- Returns `boolean`

Defined at line 408.

### `close`

`cheatsheet.close()`

Closes the cheat sheet and returns to the window it was opened from.

Defined at line 413.

### `open`

`cheatsheet.open()`

Opens the cheat sheet over the editor, with the keys of the current buffer.

Defined at line 429.

### `toggle`

`cheatsheet.toggle()`

Opens the cheat sheet, or closes it when it is open.

Defined at line 486.

## Internal functions

### `which_key_notation`

`which_key_notation(key, opts)`

`key` with a leading leader written as \<leader> (or \<localleader>), and \<C-H> as \<C-h>, the way which-key and the config's specs write keys.

| Parameter | Type | Description |
| --- | --- | --- |
| `key` | `string` | keytrans() notation |
| `opts` | `{ leader?: string, localleader?: string }` | keytrans() of each leader |

- Returns `string`

Defined at line 39.

### `sort_rows`

`sort_rows(rows)`

Sorts rows by key, ignoring case, so \<leader>b and \<leader>B sit together, the lower-case one first.

| Parameter | Type | Description |
| --- | --- | --- |
| `rows` | `CheatsheetRow[]` |  |

Defined at line 101.

### `truncate`

`truncate(text, width)`

`text` cut to `width` display columns, ending in … when cut.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |
| `width` | `integer` |  |

- Returns `string`

Defined at line 216.

### `pad`

`pad(text, width)`

`text` padded with spaces to `width` display columns.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |
| `width` | `integer` |  |

- Returns `string`

Defined at line 235.

### `render_card`

`render_card(card, index, width)`

A card as lines of segments, each line exactly `width` columns wide. The key column is as wide as the card's longest key, up to key_max; the description takes the rest, less the mode tags at the right.

| Parameter | Type | Description |
| --- | --- | --- |
| `card` | `CheatsheetCard` |  |
| `index` | `integer` | the card's place, for its header colour |
| `width` | `integer` |  |

- Returns `CheatsheetSegment[][]`

Defined at line 245.

### `render`

`render(cards, width)`

The buffer's text and highlights for the cards laid out in `width` columns.

| Parameter | Type | Description |
| --- | --- | --- |
| `cards` | `CheatsheetCard[]` |  |
| `width` | `integer` |  |

- Returns `string[]`: lines, { line: integer, col: integer, end_col: integer, hl: string }[] marks

Defined at line 274.

### `get_hl`

`get_hl(group)`

A highlight group's resolved colours, links followed.

| Parameter | Type | Description |
| --- | --- | --- |
| `group` | `string` |  |

- Returns `vim.api.keyset.get_hl_info`

Defined at line 315.

### `set_highlights`

`set_highlights()`

Defines the Cheatsheet\* groups from the current theme: each header band is the background of one of the theme's syntax colours, with the float's background as its text. Run on open and again on ColorScheme.

Defined at line 321.

### `win_config`

`win_config()`

The float's size and place: 90% of the editor, centred.

- Returns `vim.api.keyset.win_config`

Defined at line 352.

### `redraw`

`redraw()`

Lays the cards out again for the float's current width and filter.

Defined at line 365.

## Settings and values

### `modes`

The modes read, in tag order. Visual is "x", not "v": "v" also lists select-mode mappings.

Default: `{ "n", "x", "o", "i", "t", "c" }`

Defined at line 24.

### `card_width`

Default: `48`

Defined at line 26.

### `gap`

Default: `2`

Defined at line 27.

## Types

### `utils.cheatsheet`

Defined at line 6.

### `CheatsheetRow`

| Field | Type | Description |
| --- | --- | --- |
| `key` | `string` | as which-key writes it: \<leader>ff, \<C-h> |
| `desc` | `string` |  |
| `modes` | `string[]` | the modes other than normal it is mapped in, as tags: x, o, i, t, c |
| `buffer` | `boolean` | mapped in the current buffer only |

Defined at line 13.

### `CheatsheetCard`

| Field | Type | Description |
| --- | --- | --- |
| `title` | `string` |  |
| `rows` | `CheatsheetRow[]` |  |

Defined at line 17.

### `CheatsheetPlacement`

| Field | Type | Description |
| --- | --- | --- |
| `card` | `integer` | index into the cards |
| `col` | `integer` | 1-based column |
| `row` | `integer` | 0-based line in that column where the card starts |

Defined at line 22.

### `CheatsheetSegment`

One of: `{ [1]: string, [2]?: string } text and highlight group`.

Defined at line 211.

### `CheatsheetState`

| Field | Type | Description |
| --- | --- | --- |
| `win` | `integer` |  |
| `buf` | `integer` |  |
| `from` | `integer` | the window it was opened from |
| `cards` | `CheatsheetCard[]` |  |
| `filter?` | `string` |  |

Defined at line 346.
