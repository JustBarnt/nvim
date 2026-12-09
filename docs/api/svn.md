# `utils.svn`

SVN signs for working copies at work: a mini.diff source (lua/plugins/git/svn.lua) whose reference text is the file's BASE copy, the pristine text svn keeps under .svn. Reading it needs no server, so signs work offline. Git files fail to attach here and stay with gitsigns.

Source: `lua/utils/svn.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `run`

`svn.run(args, cwd, on_done)`

Runs svn with `args` in `cwd` and calls `on_done` on the main loop. Every svn call goes through here, so tests can replace it. --non-interactive: a credential prompt would wait forever on a hidden stdin. text: \r\n becomes \n.

| Parameter | Type | Description |
| --- | --- | --- |
| `args` | `string[]` |  |
| `cwd` | `string` |  |
| `on_done` | `fun(result: { code: integer, stdout: string })` |  |

Defined at line 32.

### `parse_info`

`svn.parse_info(xml)`

The working copy root and repository-relative URL from `svn info --xml`, or nil when either is missing.

| Parameter | Type | Description |
| --- | --- | --- |
| `xml` | `string` |  |

- Returns `{ root: string, url: string }?`

Defined at line 65.

### `branch`

`svn.branch(url)`

What the statusline shows for a repository-relative URL. Work repos lay out `^/<Project>/trunk`, `branches/<name>` and `tags/<name>`, in any case: trunk, the branch name alone as Git shows one, or tags/\<name>. Any other layout: the URL without ^/.

| Parameter | Type | Description |
| --- | --- | --- |
| `url` | `string` |  |

- Returns `string`

Defined at line 79.

### `refresh`

`svn.refresh(buf)`

Sets the buffer's reference text: its BASE copy (`svn cat` reads a working-copy path at BASE, offline). A file svn can't cat: '' when it is unversioned (?) or scheduled for addition (A), so every line shows as added, as gitsigns' attach_to_untracked does; nothing for anything else (ignored, missing).

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 117.

### `parse_blame`

`svn.parse_blame(xml)`

The lines of `svn blame --xml`, by line number. Lines with no commit are left out.

| Parameter | Type | Description |
| --- | --- | --- |
| `xml` | `string` |  |

- Returns `table<integer, utils.svn.BlameLine>`

Defined at line 201.

### `base_line`

`svn.base_line(hunks, line)`

The BASE line that a buffer line was, through mini.diff's hunks, or nil when the line is new or changed (not committed yet). A delete hunk's buf_start is the line above the deleted lines.

| Parameter | Type | Description |
| --- | --- | --- |
| `hunks` | `{ type: string, buf_start: integer, buf_count: integer, ref_start: integer, ref_count: integer }[]` |  |
| `line` | `integer` |  |

- Returns `integer?`

Defined at line 221.

### `relative_time`

`svn.relative_time(then_, now)`

"3 days ago", as gitsigns' \<author_time:%R> shows it.

| Parameter | Type | Description |
| --- | --- | --- |
| `then_` | `integer` | seconds since the epoch |
| `now` | `integer` |  |

- Returns `string`

Defined at line 255.

### `show_blame`

`svn.show_blame(buf)`

Current-line blame at the end of the cursor's line, formatted as gitsigns' current_line_blame_formatter in lua/plugins/git/git.lua: `<author> | <relative time> - <summary>`.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 383.

### `blame_line`

`svn.blame_line(buf)`

`<leader>hb`: the cursor line's revision, author, date and whole log message in a float.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 415.

### `toggle_blame`

`svn.toggle_blame(buf)`

`<leader>ugb`: current-line blame off or on again for the buffer.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 438.

### `on_attach`

`svn.on_attach(buf)`

The SVN keys for one buffer, on the same keys as Utils.git.gitsigns_on_attach. No stage keys: SVN has no index.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 445.

### `diff_this`

`svn.diff_this()`

`<leader>hd`: the current buffer beside its BASE text in diff mode, BASE on the left as gitsigns' diffthis puts the index. The BASE buffer is a scratch buffer that goes when its window closes.

Defined at line 522.

### `source`

`svn.source()`

The mini.diff source. No apply_hunks: SVN has nothing to stage.

- Returns `table`

Defined at line 596.

## Internal functions

### `peg`

`peg(path)`

A path as svn reads it: a trailing @ is an empty peg revision, so an @ in the name stays part of the name.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 49.

### `unescape`

`unescape(text)`

XML text with its five entities turned back into characters: a path may hold &.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |

- Returns `string`

Defined at line 58.

### `buf_path`

`buf_path(buf)`

The buffer's file, or "" when it has none. A new file not yet on disk keeps its name, so it shows as added.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `string`

Defined at line 98.

### `set_ref`

`set_ref(buf, text)`

Sets mini.diff's reference text; pcall, as the buffer may have been disabled while svn ran.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `text` | `string?` |  |

Defined at line 109.

### `watch`

`watch(root, buf)`

Watches \<root>/.svn for wc.db: svn update, commit and revert all write it, and BASE may have changed. SQLite writes wc.db-journal beside it, so either name counts. Debounced: one update writes many times.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `buf` | `integer` |  |

Defined at line 147.

### `unwatch`

`unwatch(root, buf)`

Drops the buffer from its working copy's watcher, and stops the watcher when no buffer is left.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `buf` | `integer` |  |

Defined at line 176.

### `epoch`

`epoch(iso)`

Seconds since the epoch of svn's UTC date (2026-12-01T14:21:48.123456Z), or nil when it doesn't parse.

| Parameter | Type | Description |
| --- | --- | --- |
| `iso` | `string` |  |

- Returns `integer?`

Defined at line 239.

### `cached`

`cached(cache, key, wait_key, fetch, on_value)`

Calls `on_value` with `cache[key]`, starting `fetch` the first time; callers that come while it runs wait for the same answer.

| Parameter | Type | Description |
| --- | --- | --- |
| `cache` | `table` |  |
| `key` | `any` |  |
| `wait_key` | `string` |  |
| `fetch` | `fun(done: fun(value: any))` |  |
| `on_value` | `fun(value: any)` |  |

Defined at line 294.

### `get_blame`

`get_blame(buf, state, on_blame)`

The buffer's BASE blame: `svn blame` at the BASE peg, so line numbers match the reference text. Contacts the server; false when it fails (offline), until BASE changes.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `state` | `utils.svn.Buf` |  |
| `on_blame` | `fun(blame: table<integer, utils.svn.BlameLine>\|false)` |  |

Defined at line 317.

### `get_message`

`get_message(buf, state, rev, on_message)`

The log message of a revision, from the file's history (it holds every revision its blame names).

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `state` | `utils.svn.Buf` |  |
| `rev` | `string` |  |
| `on_message` | `fun(message: string\|false)` |  |

Defined at line 335.

### `line_info`

`line_info(buf, line, on_info)`

What blame knows about a buffer line, then and as it fills in: `on_info(info)` with nil fields still unknown. `pending` is true while svn has yet to answer.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `line` | `integer` |  |
| `on_info` | `fun(info: { uncommitted?: boolean, entry?: utils.svn.BlameLine, message?: string\|false, pending?: boolean })` |  |

Defined at line 351.

### `blame_on`

`blame_on(buf)`

Whether current-line blame is on for the buffer: on unless \<leader>ugb turned it off.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `boolean`

Defined at line 376.

### `attach`

`attach(buf)`

The source's attach: `svn info` on the file's folder, then the watcher and the reference text, or MiniDiff.fail_attach when the folder is not in a working copy. false when there is nothing to ask about.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `false?`

Defined at line 551.

### `detach`

`detach(buf)`

The source's detach, called when mini.diff disables the buffer (:edit, unload).

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 583.

## Types

### `utils.svn`

Defined at line 6.

### `utils.svn.Buf`

| Field | Type | Description |
| --- | --- | --- |
| `root?` | `string` | the working copy root, set once `svn info` answered |
| `failed?` | `boolean` | not in a working copy: never asked again until the buffer is unloaded |
| `blame?` | `table<integer, utils.svn.BlameLine>\|false` | BASE's blame by line, false when svn blame failed |

Defined at line 12.

### `utils.svn.Watch`

| Field | Type | Description |
| --- | --- | --- |
| `event` | `uv.uv_fs_event_t` |  |
| `timer` | `uv.uv_timer_t` |  |
| `bufs` | `table<integer, true>` |  |

Defined at line 22.

### `utils.svn.BlameLine`

| Field | Type | Description |
| --- | --- | --- |
| `rev` | `string` |  |
| `author` | `string` |  |
| `date` | `string` | ISO 8601, UTC, as svn writes it |

Defined at line 197.
