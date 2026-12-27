# Git

Signs, hunk keys and current-line blame come from gitsigns, commits and branches from Neogit, and diffs, file history and
merge conflicts from [diffview-plus](https://github.com/dlyongemallo/diffview-plus.nvim), the maintained fork of
diffview. The terminal only. SVN working copies have their own page: [SVN](svn.md).

The config's part: `lua/plugins/git/git.lua`.

## Keys

| Key | What it does |
| --- | --- |
| `<leader>gg` | Neogit |
| `<leader>gd` | Diff the working tree and the index: a file list and both sides |
| `<leader>gh` | The current file's history |
| `<leader>gb` | What the current branch changed since it left another one (asks which) |
| `<leader>gq` | Close the diff or history view |

## Merge conflicts

During a merge or rebase, `<leader>gd` lists the conflicted files and opens each in the merge view.

| Key | What it does |
| --- | --- |
| `]x` `[x` | Next and previous conflict |
| `<leader>co` `<leader>ct` | Take ours, or theirs, for the conflict under the cursor |
| `<leader>cb` `<leader>ca` | Take the common ancestor, or both |

`g?` in any of its windows lists the rest.
