# Obsidian

[obsidian.nvim](https://github.com/obsidian-nvim/obsidian.nvim) edits the SecondBrain vault (`D:\Obsidian\SecondBrain`)
alongside the Obsidian app: daily notes from the vault's template, links that complete and follow, backlinks, tags,
and renames that fix the links to a note.

The terminal only, and only on a machine with the vault; elsewhere the spec is disabled. It loads for a Markdown file
in the vault, for `:Obsidian` or for a `<leader>n` key, so other Markdown files never load it.

Code: the spec in `lua/plugins/notes/obsidian.lua`, and [`utils.notes`](../api/notes.md) (`lua/utils/notes.lua`) for
the vault's path, note names and buffer settings.

## Keys

| Key | What it does |
| --- | --- |
| `<leader>nd` | Today's daily note, created from `Templates/Daily.md` when missing |
| `<leader>ny` `<leader>nt` | Yesterday's and tomorrow's daily notes, weekends included |
| `<leader>nD` | Pick a daily note |
| `<leader>nf` | Find a note by name |
| `<leader>ng` | Grep the vault |
| `<leader>nb` | The current note's backlinks |
| `<leader>nr` | Rename the current note and fix every link to it |
| `<leader>n#` | Pick a tag, then a note with it |
| `<leader>no` | Open the current note in the Obsidian app |

obsidian.nvim sets more keys in a note's buffer: `gf` and `<CR>` on a link follow it, `<CR>` on a task toggles it
between `[ ]` and `[x]`, on any other line makes it a task, and on a tag picks its notes, and `]o` `[o` go to the next and previous link. `:Obsidian`
alone picks from every command.

## Living with the Obsidian app

The settings match the vault's own (`.obsidian/daily-notes.json`, `templates.json`, `app.json`): daily notes in
`Daily/YYYY/MMM/` named `YYYY-MM-DD` (`Daily/2026/Dec/2026-12-14.md`), templates in `Templates/`, attachments in
`Attachments/`, wiki links. A note's title is its file name, so a daily note's H1 is `# 2026-12-14`. A new note is
named by its title, as Obsidian names it, without the characters Obsidian refuses in a file name.

Neovim leaves the vault as Obsidian would:

- **Frontmatter is never rewritten.** obsidian.nvim's frontmatter writes are off: on every save they would add its
  `id` and `aliases` keys in its own layout. The templates write a note's frontmatter, and a template's is copied as
  it is.
- **New notes are LF**, as every note in the vault is. Without it a new note on Windows is CRLF, and the rollover
  plugin, which splits lines on `\n` only, never removes the tasks it carried from it. Two causes are covered: a note
  created with `:edit` gets `fileformat=unix`, and the spec's `config` replaces obsidian.nvim's private
  `obsidian.util.write_file`, which wrote the notes it creates (daily notes included) in text mode, so CRLF.
- **A note is written in place.** The vault's buffers set `backupcopy=yes`, and the backup goes to Neovim's state
  folder (`backupdir`, for every file). The default may write a new file over the old one, after a `4913` test file
  and a `<note>~` backup beside the note, and Obsidian and Sync see each of them as a change in the vault.

Rename a note in Neovim with `<leader>nr`. Obsidian fixes links only for renames made in Obsidian; a file renamed in
the explorer or the shell breaks every link to it.

## Inside Obsidian

Obsidian's Vim Motions plugin can run this config's Neovim headless, as its editing engine. Set its "Neovim
configuration path" to `~/.config/nvim/obsidian-host.lua`, the same value on every machine. That file sets
`vim.g.obsidian`, puts this folder back on the runtimepath (the plugin starts Neovim with `--clean`) and runs
`init.lua`, so the host shares the config and the data folder with the terminal.

The host is a second restricted host, like VSNeo: a plugin loads in it only when its spec sets `obsidian = true`, which
which-key and flash do, and nothing is installed or checked for updates, lazy.nvim included. obsidian.nvim, Mason, the
language servers and the pickers stay out: Obsidian owns the notes and the window. `user/keymaps_obsidian.lua` loads
after `user/keymaps.lua` and maps the vault's keys, each running an Obsidian command with `:Ob`:

| Keys | Obsidian command |
| --- | --- |
| `<leader>h`, `<leader>j`, `<leader>r`, `<leader>n` | Home, journal, read later, new note (QuickAdd) |
| `<leader>dd`, `dp`, `dn`, `df`, `du` | Today's daily note, previous, next, pull tasks forward, undo |
| `<leader>at`, `ab`, `af`, `ap`, `ad` | Add a work, blocking, due-date, personal or detour task (QuickAdd) |
| `<leader>td`, `<leader>tx` | Edit the task under the cursor, toggle it done |
| `<leader>ff`, `fg`, `ft`, `fb`, `<leader>p` | Quick switcher, vault search, task search, backlinks, command palette |
| `gf` | Follow the link |
| `<S-h>`, `<S-l>` | Previous and next tab (`workspace:previous-tab`, `workspace:next-tab`) |

It also deletes `<leader>rw`, which would make a lone `<leader>r` wait for `timeoutlen`. The keys are set again once
lazy.nvim has loaded the plugins that load late, so a plugin's own key cannot replace one of them, and which-key's
groups `<leader>a`, `d`, `f` and `t` are renamed to Add task, Daily notes, Find and Tasks (the terminal names them
Debug, Files and so on). Untested in the app: whether `:Ob` or `:ob` runs these command ids, whether the two tab ids
exist, whether the renamed groups show in which-key, and whether a plugin-defined `<leader>f*` key of Vim Motions wins
over the same key here.

## What it doesn't do

Not every Obsidian feature has a Neovim side. These stay in the app:

- The Tasks plugin's queries and Bases' views show as their code blocks.
- QuickAdd captures and the rollover of unfinished tasks run only in Obsidian.
- Folder notes open as plain notes.
