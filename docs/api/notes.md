# `utils.notes`

The Obsidian vault's side of obsidian.nvim (lua/plugins/notes/obsidian.lua): where the vault is, how a new note is named, and the buffer settings that keep Obsidian and Obsidian Sync from seeing anything Obsidian wouldn't write.

Source: `lua/utils/notes.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `has_vault`

`notes.has_vault(vault)`

Whether the vault exists on this machine. A stat, cheap enough for a spec that is read at every start.

| Parameter | Type | Description |
| --- | --- | --- |
| `vault?` | `string` | defaults to M.vault |

- Returns `boolean`

Defined at line 13.

### `note_id`

`notes.note_id(title)`

A new note's file name, without `.md`: the title as typed, as Obsidian names a note. obsidian.nvim's own choices are a random id or a slug, both unlike the vault's names. Drops the characters Obsidian refuses in a file name (`\ / : * ? " < > |`, which Windows refuses too, and `# ^ [ ]`, which break links), and falls back to a time stamp when nothing is left.

| Parameter | Type | Description |
| --- | --- | --- |
| `title?` | `string` |  |

- Returns `string`

Defined at line 23.

### `setup_buffers`

`notes.setup_buffers(vault)`

Settings for the vault's buffers, set before obsidian.nvim loads so they hold for every way a note is opened. - A new note is LF, as every note in the vault is: the Windows default (`fileformats=dos,unix`) makes it CRLF, and

```text
  the rollover plugin splits lines on "\n", so a CRLF note's carried tasks are never removed from it.
```

- `backupcopy=yes` writes over the file in place. `auto` may rename the original to a backup and write a new file,

```text
  and it first writes a `4913` test file in the note's folder; Obsidian and Sync see both as vault changes.
```

| Parameter | Type | Description |
| --- | --- | --- |
| `vault?` | `string` | defaults to M.vault |

Defined at line 34.

## Settings and values

### `vault`

The SecondBrain vault. The spec is disabled on a machine without it.

Default: `"D:/Obsidian/SecondBrain"`

Defined at line 8.

## Types

### `utils.notes`

Defined at line 5.
