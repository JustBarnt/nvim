# `utils.treesitter`

Treesitter helpers: whether a parser or query exists, foldexpr and indentexpr that fall back when one doesn't, and grammar sources fetched with git so parsers compile without curl.

Source: `lua/utils/treesitter.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `reset`

`treesitter.reset()`

Forgets cached query lookups, so a parser installed since then is seen.

Defined at line 11.

### `have`

`treesitter.have(what, query)`

Whether a parser (and optionally a query) exists for a buffer or filetype. Counts parsers bundled with Neovim as well as ones nvim-treesitter installed, because language.add finds any parser on the runtimepath.

| Parameter | Type | Description |
| --- | --- | --- |
| `what?` | `string\|integer` | filetype, or buffer number (default: current buffer) |
| `query?` | `string` | query name such as "highlights", "folds" or "textobjects" |

- Returns `boolean`

Defined at line 33.

### `grammar_dir`

`treesitter.grammar_dir(url)`

Folder for a grammar repo's source. Keyed by repo, because some repos hold several parsers (typescript and tsx).

| Parameter | Type | Description |
| --- | --- | --- |
| `url` | `string` |  |

- Returns `string`

Defined at line 53.

### `use_fetched_grammars`

`treesitter.use_fetched_grammars()`

Points each parser's install_info at its fetched source, when that source is at the revision nvim-treesitter pins. Others keep the normal download. Run from `User TSUpdate`: nvim-treesitter reloads its parser table and fires that event before every install.

Defined at line 70.

### `register_fetch_hook`

`treesitter.register_fetch_hook()`

Creates the `User TSUpdate` hook that makes every install compile from the fetched sources. Called from the plugin's init and again from its build: when lazy.nvim installs a missing plugin at startup, it runs build before any plugin's init. The augroup is cleared each time, so calling it twice leaves one hook.

Defined at line 85.

### `fetch`

`treesitter.fetch(langs)`

Fetches each language's grammar at the revision nvim-treesitter pins: one commit, no history, a few repos at a time. Returns a task whose result is the languages that failed; it completes on the main loop, so on_complete callbacks can call any API.

| Parameter | Type | Description |
| --- | --- | --- |
| `langs` | `string[]` |  |

- Returns `vim.async.Task`

Defined at line 105.

### `foldexpr`

`treesitter.foldexpr()`

'foldexpr' for buffers with a parser: Treesitter folds when the language has a folds query, else no folds ("0") rather than an error.

Defined at line 147.

### `indentexpr`

`treesitter.indentexpr()`

'indentexpr' for buffers with a parser: nvim-treesitter's indent when the language has an indents query, else -1, which keeps the current line's indent.

Defined at line 153.

### `xml_indent`

`treesitter.xml_indent(buf, ft)`

For XML filetypes, indents with Neovim's own XmlIndentGet instead of Treesitter; true when it did. nvim-treesitter's indentexpr collects the indent captures of the whole file on every call (get_indents in nvim-treesitter's indent.lua, cached per tree root, and every edit makes a new root): 5.8 s per new line in a 2.4 MB XML file, against 27 ms here. The second argument is 0, not the script's own 1: with 1 it finds tags through regex syntax groups, which Treesitter highlighting replaces, and indents nothing.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `ft` | `string` |  |

- Returns `boolean`

Defined at line 168.

## Internal functions

### `have_query`

`have_query(lang, query)`

Whether `lang` has the named query, cached: foldexpr and indentexpr ask on every line, and query.get parses the query files.

| Parameter | Type | Description |
| --- | --- | --- |
| `lang` | `string` |  |
| `query` | `string` |  |

- Returns `boolean`

Defined at line 20.

### `fetched_revision`

`fetched_revision(dir)`

Commit checked out in a fetched grammar folder. Reads the file, not `git rev-parse`, because the TSUpdate hook checks every parser nvim-treesitter knows (hundreds) each time it runs.

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

- Returns `string?`

Defined at line 62.

## Types

### `utils.treesitter`

Defined at line 5.
