# Solution view

The solution view shows a Visual Studio solution in the explorer as Solution Explorer does: solution folders,
projects, filters and files, in Visual Studio's order. `<leader>ff`, `g/` and `<leader>sw` cover the solution's files
the same way.

The terminal only: in VSNeo, `<leader>e` opens Visual Studio's own Solution Explorer.

It is the plugin [slnview.nvim](https://github.com/JustBarnt/slnview.nvim), spec in `lua/plugins/ui/slnview.lua`, with
its checkout in `D:/Personal/Github/slnview.nvim`. `:h slnview` covers opening, what the tree shows, search, the
pickers, the options, the Lua API and what to do after a Snacks update.

## Keys

| Key | Where | What it does |
| --- | --- | --- |
| `<leader>e` | Anywhere | Open the explorer, in the view last used for the solution |
| `S` | Explorer list | Switch between the file view and the solution view |
| `gs` | Explorer list | Choose another solution, when the folder holds several |
| `A` | Explorer list, file view | A new .NET item, through easy-dotnet |
| `<leader>ff` | Anywhere | Files: the solution's, or the folder's |
| `g/` | Anywhere | Grep: the solution's files, or the folder |
| `<leader>sw` | Anywhere | Grep the word under the cursor |
| `<A-s>` (input), `S` (normal mode) | Those pickers | Switch between the solution and the folder view |

## In this config

The plugin's defaults are used: `vim.g.slnview` is not set. Its Snacks sources are merged in
`lua/plugins/ui/snacks.lua`, with three settings over them:

- The files and grep pickers show the line count in the preview title, as the other pickers do.
- The explorer shows git-ignored files.
- `A` adds a .NET item. It isn't in the solution view yet.

To drop the project names from the files picker, add `show_project = false` to `solution_files` there.

The choices it remembers are in `slnview.json` in `stdpath("state")`.
