# SVN

Files in an SVN working copy get what gitsigns gives files in a Git repository: signs for added, changed and deleted
lines, hunk keys, the branch and counts in the statusline, and the current line's blame. The changes are measured
against BASE, the copy svn keeps under `.svn`, so everything but blame works without the server.

The terminal only, and only where `svn` is on the `PATH`. Git files stay with gitsigns.

Code: [`utils.svn`](../api/svn.md) (`lua/utils/svn.lua`), the mini.diff spec in `lua/plugins/git/svn.lua`, and the
statusline's branch item in [`utils.statusline`](../api/statusline.md).

## Signs

mini.diff draws the signs in the same column and with the same `▎` as gitsigns. A file svn doesn't know yet
(`?` in `svn status`) or has scheduled for adding (`A`) shows every line as added; an ignored file shows nothing. A new
file gets its signs once it is written.

The signs follow `svn update`, `svn commit` and `svn revert`, from Neovim or from outside it (TortoiseSVN included):
each of them writes `.svn\wc.db`, and a change there reads BASE again for every open file of that working copy.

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
as it does for Git. With the `^/<Project>/trunk`, `branches/<name>`, `tags/<name>` layout, in any case, the branch is
`trunk`, the branch's name, or `tags/<name>`; any other layout shows the repository path.

## Blame

The current line's blame shows at its end when the cursor rests, as gitsigns' does:
`<author> | <time ago> - <first line of the log message>`. A line that differs from BASE shows `Not committed yet`.

Blame asks the server: the first time in each buffer, `svn blame` runs for the whole file, and `svn log` for each
revision as its line is reached. Both answers are kept until BASE changes. When the server can't be reached, committed
lines show no blame; the signs and `Not committed yet` still work.
