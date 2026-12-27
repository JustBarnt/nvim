# SVN

Files in an SVN working copy get what gitsigns gives files in a Git repository: signs for added, changed and deleted
lines, hunk keys, the branch and counts in the statusline, and the current line's blame.
[svn-signs.nvim](https://github.com/justbarnt/svn-signs.nvim) does the SVN side, as a source for mini.diff;
`:h svnsigns` has its commands, options, blame and Lua API.

The terminal only, and only where `svn` is on the `PATH`. Git files stay with gitsigns.

The config's part: `lua/plugins/git/svn.lua` sets mini.diff up and maps the keys, and the statusline's branch item is in
[`utils.statusline`](../api/statusline.md).

## Keys

The same keys as in a Git buffer, set on the buffer. SVN has no index, so there are no stage keys.

| Key | What it does |
| --- | --- |
| `]h` `[h` | Next and previous hunk; Vim's own `]c` `[c` in diff mode |
| `<leader>hr` | Reset the hunk under the cursor to BASE, or the hunks in the selection |
| `<leader>hR` | Reset the whole buffer to BASE |
| `<leader>hp` | Show the BASE text of every hunk in the buffer, and hide it again |
| `<leader>hd` | Diff the buffer against BASE, BASE in a split on the left |
| `<leader>hq` `<leader>hQ` | The buffer's hunks, or every open SVN file's, in the quickfix list |
| `ih` | The hunk, as a text object: `dih`, `vih` |
| `<leader>hb` | The line's revision, author, date and whole log message in a float |
| `<leader>ugb` | Current-line blame off for the buffer, and on again |

## Changes and conflicts

`<leader>gv` lists the working copy's changed files. It works with no file open. A modified file opens in a new tab
beside its BASE text, and a conflicted one in the conflict view: yours on the left, the file with its markers in the
middle, the incoming one on the right. `:tabclose` closes it. Tree conflicts are only reported.

| Key | What it does |
| --- | --- |
| `<leader>gv` | Pick a changed file of the working copy |
| `<leader>hc` | The conflict view of the current file |
| `]x` `[x` | Next and previous conflict |
| `<leader>co` `<leader>ct` | Take mine, or theirs, for the conflict under the cursor |
| `<leader>cb` `<leader>ca` | Take the common ancestor, or both |
| `<leader>cx` | Mark the saved file resolved (`svn resolve --accept=working`) |

The `]x` to `<leader>cx` keys are set on the middle buffer of the conflict view. The take keys match diffview's for Git
([Git](git.md)).

## Statusline

The branch item shows the working copy's branch and the buffer's `+` added, `~` changed and `-` removed line counts,
as it does for Git.
