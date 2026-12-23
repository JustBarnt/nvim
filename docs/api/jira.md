# `utils.jira`

Turns bare issue keys in Markdown into links. The project keys and the base URL name a workplace, so they come from `jira.local.json` in the config's root, which git ignores: `{ "base_url": "https://jira.example.com", "projects": ["BUG"] }`. `vim.g.jira_config` names another file.

Source: `lua/utils/jira.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `link`

`jira.link(buf, first, last)`

Wraps each bare key of the configured projects in lines `first` to `last` (1-based, inclusive) as `[KEY](<base_url>/browse/KEY)`. The links are one undo step of their own.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `first` | `integer` |  |
| `last` | `integer` |  |

Defined at line 92.

## Internal functions

### `config`

`config()`

The settings file's contents, read on each use so an edit to it counts at once.

- Returns `{ base_url: string, projects: string[] }?`: config nil without a local file
- Returns `or`: with one that can't be used

Defined at line 21.

### `skip_ranges`

`skip_ranges(buf, first, last)`

The ranges of the lines `first` to `last` where Markdown holds code, a link, HTML or frontmatter. Read from the two Markdown trees only: a language injected into a code block has no code block among its parents.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `first` | `integer` |  |
| `last` | `integer` |  |

- Returns `integer[][]?`: ranges `{ start_row, start_col, end_row, end_col }`, nil without a parser

Defined at line 42.

### `inside`

`inside(ranges, row, col)`

True when the byte at `row`, `col` lies in one of `ranges`.

| Parameter | Type | Description |
| --- | --- | --- |
| `ranges` | `integer[][]` |  |
| `row` | `integer` | 0-based |
| `col` | `integer` | 0-based byte |

Defined at line 66.

### `stands_alone`

`stands_alone(line, s, e)`

True when the key at bytes `s` to `e` is a word of its own, not a part of a name, a path or a URL. A bare URL has no Treesitter node, so it is told apart by its text.

| Parameter | Type | Description |
| --- | --- | --- |
| `line` | `string` |  |
| `s` | `integer` |  |
| `e` | `integer` |  |

Defined at line 79.
