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

Defined at line 31.

### `parse_info`

`svn.parse_info(xml)`

The working copy root and repository-relative URL from `svn info --xml`, or nil when either is missing.

| Parameter | Type | Description |
| --- | --- | --- |
| `xml` | `string` |  |

- Returns `{ root: string, url: string }?`

Defined at line 64.

### `branch`

`svn.branch(url)`

What the statusline shows for a repository-relative URL. Work repos lay out `^/<Project>/trunk`, `branches/<name>` and `tags/<name>`, in any case: trunk, the branch name alone as Git shows one, or tags/\<name>. Any other layout: the URL without ^/.

| Parameter | Type | Description |
| --- | --- | --- |
| `url` | `string` |  |

- Returns `string`

Defined at line 78.

### `refresh`

`svn.refresh(buf)`

Sets the buffer's reference text: its BASE copy (`svn cat` reads a working-copy path at BASE, offline). A file svn can't cat: '' when it is unversioned (?) or scheduled for addition (A), so every line shows as added, as gitsigns' attach_to_untracked does; nothing for anything else (ignored, missing).

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 116.

### `on_attach`

`svn.on_attach(buf)`

The SVN keys for one buffer, on the same keys as Utils.git.gitsigns_on_attach. No stage keys: SVN has no index.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 190.

### `diff_this`

`svn.diff_this()`

`<leader>hd`: the current buffer beside its BASE text in diff mode, BASE on the left as gitsigns' diffthis puts the index. The BASE buffer is a scratch buffer that goes when its window closes.

Defined at line 239.

### `source`

`svn.source()`

The mini.diff source. No apply_hunks: SVN has nothing to stage.

- Returns `table`

Defined at line 313.

## Internal functions

### `peg`

`peg(path)`

A path as svn reads it: a trailing @ is an empty peg revision, so an @ in the name stays part of the name.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 48.

### `unescape`

`unescape(text)`

XML text with its five entities turned back into characters: a path may hold &.

| Parameter | Type | Description |
| --- | --- | --- |
| `text` | `string` |  |

- Returns `string`

Defined at line 57.

### `buf_path`

`buf_path(buf)`

The buffer's file, or "" when it has none. A new file not yet on disk keeps its name, so it shows as added.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `string`

Defined at line 97.

### `set_ref`

`set_ref(buf, text)`

Sets mini.diff's reference text; pcall, as the buffer may have been disabled while svn ran.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |
| `text` | `string?` |  |

Defined at line 108.

### `watch`

`watch(root, buf)`

Watches \<root>/.svn for wc.db: svn update, commit and revert all write it, and BASE may have changed. SQLite writes wc.db-journal beside it, so either name counts. Debounced: one update writes many times.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `buf` | `integer` |  |

Defined at line 144.

### `unwatch`

`unwatch(root, buf)`

Drops the buffer from its working copy's watcher, and stops the watcher when no buffer is left.

| Parameter | Type | Description |
| --- | --- | --- |
| `root` | `string` |  |
| `buf` | `integer` |  |

Defined at line 173.

### `attach`

`attach(buf)`

The source's attach: `svn info` on the file's folder, then the watcher and the reference text, or MiniDiff.fail_attach when the folder is not in a working copy. false when there is nothing to ask about.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `false?`

Defined at line 268.

### `detach`

`detach(buf)`

The source's detach, called when mini.diff disables the buffer (:edit, unload).

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 300.

## Types

### `utils.svn`

Defined at line 6.

### `utils.svn.Buf`

| Field | Type | Description |
| --- | --- | --- |
| `root?` | `string` | the working copy root, set once `svn info` answered |
| `failed?` | `boolean` | not in a working copy: never asked again until the buffer is unloaded |

Defined at line 11.

### `utils.svn.Watch`

| Field | Type | Description |
| --- | --- | --- |
| `event` | `uv.uv_fs_event_t` |  |
| `timer` | `uv.uv_timer_t` |  |
| `bufs` | `table<integer, true>` |  |

Defined at line 21.
