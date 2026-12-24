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

## Statusline

The branch item shows the working copy's branch and the buffer's `+` added, `~` changed and `-` removed line counts,
as it does for Git.
