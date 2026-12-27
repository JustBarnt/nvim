# The configuration

One `init.lua` configures Neovim for two hosts on Windows: the terminal and VSNeo, the Visual Studio extension that
runs Neovim headless. This page maps the whole config: what starts in what order, where each kind of file lives, how
plugins load in each host, and how to check a change.

Code: [`utils`](api/utils.md) (the module loader, in `lua/utils/init.lua`), and the files named in each section.
How the parts work inside is in [the architecture](architecture.md).

## Starting up

`init.lua` runs these steps in order:

1. A check for Neovim 0.13 or newer. An older one gets an error message and no config.
2. The leaders: `<Space>` and `\`.
3. `Utils`, the table that loads the modules in `lua/utils/` on first use.
4. `lua/user/options.lua` and `lua/user/filetypes.lua`, in both hosts.
5. The host's own files. VSNeo: `lua/user/vsneo.lua` and `lua/user/keymaps_vsneo.lua`. Terminal:
   `lua/user/keymaps_terminal.lua`, `lua/user/commands.lua`, `lua/user/diagnostics.lua`, and the set-up of focus
   mode, Notepad++ lines and `:VcxprojDatabase`.
6. `lua/user/keymaps.lua` and `lua/user/autocmds.lua`, in both hosts.
7. lazy.nvim, which loads the plugins.

Why this order, and what each step guards against, is in
[Start-up and the two hosts](architecture.md#start-up-and-the-two-hosts).

## Folders

| Folder | Holds |
| --- | --- |
| `lua/user/` | Options, keymaps, autocmds, commands, filetypes, the tool table (`lsp.lua`), VSNeo's settings |
| `lua/plugins/<area>/` | One lazy.nvim spec per plugin, in the areas ui, editing, coding, lsp, formatting, git and dap |
| `lua/utils/` | The modules behind the features, reached as `Utils.<name>`. Their functions are in the [code reference](api.md) |
| `after/lsp/<server>.lua` | A language server's settings, named as lspconfig names the server |
| `lua/overseer/component/user/` | An Overseer component, which Overseer finds by its `require` path |
| `scripts/` | `check.ps1`, `check.nu` and the documentation generator |
| `tests/` | The mini.test files, their helpers and fixtures. `tests/README.md` explains how to write one |
| `docs/`, `doc/` | This documentation, as Markdown and as `:help`. Only `docs/` is edited by hand |

`lazy-lock.json` pins the plugin versions. `:Lazy update` and `:Lazy sync` change it, so run them only when you mean to
move versions.

## Plugins

A plugin is a lazy.nvim spec in `lua/plugins/<area>/<name>.lua`: a file that returns the spec table. lazy.nvim
imports `lua/plugins/*.lua` only, so `lua/plugins/init.lua` imports each area's folder. A new area needs a line
there.

| Area | Plugins |
| --- | --- |
| ui | snacks.nvim (pickers, explorer, notifications, input, terminal), which-key, trouble, edgy, bufferline, grug-far, mini.icons, stormy-night (own theme), blink.indent, numb, nvim-origami, time-machine, tiny-code-action, tiny-inline-diagnostic, todo-comments |
| editing | flash (a fork), nvim-autopairs, guess-indent, sort.nvim, nvim-surround, ts-comments |
| coding | blink.cmp for completion, with blink.compat for Overseer's nvim-cmp source in task forms; overseer for tasks |
| lsp | nvim-lspconfig, mason, lazydev, rustaceanvim and crates.nvim, easy-dotnet, SchemaStore, classlayout |
| formatting | conform |
| git | neogit with diffview-plus ([Git](features/git.md)), gitsigns; mini.diff for SVN ([SVN](features/svn.md)) |
| dap | nvim-dap with nvim-dap-view |
| notes | obsidian.nvim ([Obsidian](features/obsidian.md)) |
| (top level) | nvim-treesitter and its textobjects, in `lua/plugins/treesitter.lua` |

Keys that call a plugin are in that plugin's spec. Keys that don't are in `lua/user/keymaps*.lua`; all of them are in
the [keymaps cheat sheet](keymaps.md).

### Plugins in VSNeo

In VSNeo a plugin loads only when its spec sets `vsneo = true`; the terminal uses every spec. Five specs opt in:
nvim-treesitter, nvim-treesitter-textobjects, nvim-surround, sort.nvim and ts-comments.nvim.

```lua
-- lua/plugins/editing/sort.lua: the spec loads in both hosts
return {
  "sQVe/sort.nvim",
  vsneo = true,
  cmd = "Sort",
  keys = {
    { "<leader>cs", "<CMD>Sort<CR>", mode = "v", desc = "Sort Items" },
  },
}
```

The rule covers dependencies too: lazy.nvim asks of each plugin, dependencies included, whether it may load. A
dependency of a VSNeo plugin needs `vsneo = true` as well, or it stays out and the plugin lacks it.

Obsidian's Vim Motions plugin runs the same config as a second restricted host (`vim.g.obsidian`, set by
`obsidian-host.lua`), with the same rule under the name `obsidian = true`;
[Inside Obsidian](features/obsidian.md#inside-obsidian) has it.

What stays out of VSNeo, and why: Visual Studio owns files, rendering, insert mode and the debugger, so LSP,
formatters, DAP, completion, autopairs, UI plugins and session plugins are terminal only.

VSNeo installs nothing. It reads the plugins, Treesitter parsers and Mason packages that the terminal Neovim
installed into the shared `nvim-data`, so start the terminal Neovim once first.

## Language servers and tools

`lua/user/lsp.lua` lists every language server, formatter and debug adapter, and where each comes from. One entry per
tool:

| Field | Meaning |
| --- | --- |
| `lsp` | The lspconfig name. The server is enabled with `vim.lsp.enable`, and its settings are in `after/lsp/<lsp>.lua`, named exactly so |
| `mason` | The Mason package. Mason installs it when it is missing |
| `only_if_missing` | An executable name. The Mason package is installed only when no such executable is on `PATH`, so a system install wins |

To add a language server:

1. Add its entry to `lua/user/lsp.lua`:

   ```lua
   { lsp = "taplo", mason = "taplo" },
   ```

2. When it needs settings, add `after/lsp/taplo.lua`, which returns a `vim.lsp.Config` table.
3. Start the terminal Neovim. Mason installs the package, and the server starts for the current buffer.

rust-analyzer (rustup, started by rustaceanvim) and Roslyn (started by easy-dotnet) are not in the table. qmlls is,
with no `mason` field, because it comes from the Qt installation ([qmlls](features/qml.md)).

## Options

`lua/user/options.lua` sets the options for both hosts, grouped by purpose. These differ by host:

| Option | Terminal | VSNeo |
| --- | --- | --- |
| `mouse` | `a` | `nvi` |
| `cmdheight` | 1 | 0 |
| `number`, `relativenumber` | on | off |
| `jumpoptions`, `scrolloff`, `sidescrolloff`, `smoothscroll` | set | Neovim's defaults |
| `statusline` | [the config's own](api/statusline.md) | not set: VSNeo draws one under each Visual Studio editor |
| `statuscolumn` | [the config's own](api/statuscolumn.md): debugger, sign, number, fold or git; a click left of the number toggles a breakpoint | not set: no line numbers |
| `shell` | Nushell, when `nu` is installed | Neovim's default |

To change an option for one host, wrap it in the host's test, as the file does:

```lua
if not vim.g.vsneo then
  opt.scrolloff = 8
end
```

VSNeo's own settings (`vim.g.vsneo_*`) are in `lua/user/vsneo.lua`. Each is described in `docs/options.md` of the
[VSNeo repository](https://github.com/knilecrack/VSNeo).

## Checking a change

`scripts/check.ps1` runs four checks:

| Check | What it does |
| --- | --- |
| `format` | `stylua --check .` |
| `start` | A headless start in the terminal and as VSNeo (`g:vsneo` set). Any output fails it |
| `docs` | The generated documentation is current and its links resolve |
| `tests` | The mini.test files in `tests/` |

Every check uses the tests' data folders in `.tests/xdg` with `NVIM_CONFIG_TEST=1`, so none installs plugins or
parsers into the Neovim you use. It runs from any folder and exits 1 when a check fails.

```pwsh
pwsh scripts/check.ps1                                # every check
pwsh scripts/check.ps1 -File clangd,vcxproj           # only these test files
pwsh scripts/check.ps1 -File clangd -Filter check_dir # only cases whose name contains check_dir
pwsh scripts/check.ps1 -Only format,docs -Fix         # format the code and write the generated docs
```

`scripts/check.nu` takes the same arguments for Nushell:

```nu
nu scripts/check.nu --file clangd --filter check_dir
```

`Get-Help scripts/check.ps1 -Full` lists every option. The checks cannot test VSNeo's behavior inside Visual Studio:
after a change to VSNeo's files, look at `:VSNeoInfo` and `:messages` there.

### Writing the docs

Only the pages in `docs/` are written by hand. `pwsh scripts/check.ps1 -Only docs` fails when `doc/`,
`docs/keymaps.md` or `docs/api/` no longer matches the code or the pages, and names the stale file; with `-Fix` it
writes them. It fails too on Markdown the converter doesn't support, and on a link to a heading that doesn't exist.
How the generator works is in [The test harness](architecture.md#the-test-harness).
