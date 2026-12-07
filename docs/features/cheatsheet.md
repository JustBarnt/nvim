# Cheat sheet

`<leader>sk` opens a float of keymap cards over the editor: one card per which-key group (Git, Code, Search...), each
listing its keys and what they do. It reads the mappings when it opens, so it always shows the keys as they are, and
it needs no plugin of its own.

The terminal only: in VSNeo, Visual Studio has its own list of shortcuts. [Keymaps](../keymaps.md) is the full
reference by file; this is the overview at a glance.

Code: [`utils.cheatsheet`](../api/cheatsheet.md) (`lua/utils/cheatsheet.lua`). How it works inside is in
[the architecture](../architecture.md#the-cheat-sheet).

## Keys

| Key | Where | What it does |
| --- | --- | --- |
| `<leader>sk` | Anywhere | Open the cheat sheet, or close it when it is open |
| `q`, `<Esc>` | In the cheat sheet | Close it and go back to the window it was opened from |
| `/` | In the cheat sheet | Ask for a filter and show only the keys whose key or description contains it, ignoring case. An empty filter shows them all again |

The float is an ordinary read-only buffer, so the usual keys scroll it.

## The cards

Every mapping with a description is on a card, in normal, visual, operator-pending, insert, terminal and command-line
mode. The cards come in this order:

1. **This buffer**: the keys of the buffer you opened it from (LSP, filetype, gitsigns). A buffer key hides a global
   one with the same key in the same mode, as it does when you press it.
2. One card per which-key group, in the order of `Utils.ui.key_groups`. A key goes on the group with the longest
   prefix it starts with: `<leader>gh...` lands on Git Hunks if that group exists, not Git.
3. **Other**: every key under no group.

A row is the key as which-key writes it (`<leader>ff`, `<C-h>`) and its description, cut with `…` past about 30
characters. A key mapped with the same description in several modes is one row, its modes other than normal as a tag
at the right (`x` visual, `o` operator-pending, `i` insert, `t` terminal, `c` command-line). Rows are sorted by key,
ignoring case.

Left out: mappings with no description, and `<Plug>` and `<SNR>` mappings. Neovim's own defaults (`gcc`, `gx`) are
shown, as a reminder of what Neovim gives without the config.

## Layout and colours

The float covers 90% of the editor. The cards are all one width and fill as many columns as fit; each card goes into
the shortest column so far, so the columns stay even. A resized editor lays them out again.

Each card's header is a band in one of the colour scheme's syntax colours (`Function`, `String`, `Type`, `Constant`,
`Keyword`, `Special`, in turn), so the cheat sheet follows the colour scheme. Keys are bold and mode tags dimmed.

## The group names

The group names are one list, `key_groups` in `lua/utils/ui.lua`. which-key's spec names its groups from it and the
cheat sheet makes its cards from it, so a group added there shows in both.
