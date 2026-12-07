# `utils.treesitter`

Source: `lua/utils/treesitter.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `reset`

`treesitter.reset()`

Forgets cached query lookups, so a parser installed since then is seen.

Defined at line 8.

### `have`

`treesitter.have(what, query)`

Whether a parser (and optionally a query) exists for a buffer or filetype. Counts parsers bundled with Neovim as well as ones nvim-treesitter installed, because language.add finds any parser on the runtimepath.

| Parameter | Type | Description |
| --- | --- | --- |
| `what?` | `string\|integer` | filetype, or buffer number (default: current buffer) |
| `query?` | `string` | query name such as "highlights", "folds" or "textobjects" |

- Returns `boolean`

Defined at line 28.

### `grammar_dir`

`treesitter.grammar_dir(url)`

Folder for a grammar repo's source. Keyed by repo, because some repos hold several parsers (typescript and tsx).

| Parameter | Type | Description |
| --- | --- | --- |
| `url` | `string` |  |

- Returns `string`

Defined at line 48.

### `use_fetched_grammars`

`treesitter.use_fetched_grammars()`

Points each parser's install_info at its fetched source, when that source is at the revision nvim-treesitter pins. Others keep the normal download. Run from `User TSUpdate`: nvim-treesitter reloads its parser table and fires that event before every install.

Defined at line 65.

### `register_fetch_hook`

`treesitter.register_fetch_hook()`

Creates the `User TSUpdate` hook that makes every install compile from the fetched sources. Called from the plugin's init and again from its build: when lazy.nvim installs a missing plugin at startup, it runs build before any plugin's init. The augroup is cleared each time, so calling it twice leaves one hook.

Defined at line 80.

### `fetch`

`treesitter.fetch(langs, on_done)`

Fetches each language's grammar at the revision nvim-treesitter pins: one commit, no history. Runs in parallel and calls on_done (scheduled) with the languages that failed.

| Parameter | Type | Description |
| --- | --- | --- |
| `langs` | `string[]` |  |
| `on_done` | `fun(failed: string[])` |  |

Defined at line 95.

### `foldexpr`

`treesitter.foldexpr()`

Defined at line 143.

### `indentexpr`

`treesitter.indentexpr()`

Defined at line 147.

### `xml_indent`

`treesitter.xml_indent(buf, ft)`

For XML filetypes, indents with Neovim's own XmlIndentGet instead of Treesitter; true when it did. nvim-treesitter's indentexpr collects the indent captures of the whole file on every call (get_indents in nvim-treesitter's indent.lua, cached per tree root, and every edit makes a new root): 5.8 s per new line in a 2.4 MB XML file, against 27 ms here. The second argument is 0, not the script's own 1: with 1 it finds tags through regex syntax groups, which Treesitter highlighting replaces, and indents nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `ft` | `string` |  |

- Returns `boolean`

Defined at line 162.

## Internal functions

### `have_query`

`have_query(lang, query)`

| Parameter | Type | Description |
| --- | --- | --- |
| `lang` | `string` |  |
| `query` | `string` |  |

- Returns `boolean`

Defined at line 15.

### `fetched_revision`

`fetched_revision(dir)`

Commit checked out in a fetched grammar folder. Reads the file, not `git rev-parse`, because the TSUpdate hook checks every parser nvim-treesitter knows (hundreds) each time it runs.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string?`

Defined at line 57.
