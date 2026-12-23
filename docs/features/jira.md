# Jira links

Leaving insert mode in a Markdown file turns a bare issue key that you typed, such as `BUG-1234`, into
`[BUG-1234](<base>/browse/BUG-1234)`.

The terminal only. It is off in VSNeo, where Visual Studio owns insert mode, and in the Obsidian host.

Code: [`utils.jira`](../api/jira.md) (`lua/utils/jira.lua`), and the autocmds in `lua/user/autocmds.lua`.

## Settings

Make `jira.local.json` in the config's root. Git ignores it, because it names a workplace.

```json
{ "base_url": "https://jira.example.com", "projects": ["BUG"] }
```

| Field | What it is |
| --- | --- |
| `base_url` | The Jira server. Links are `<base_url>/browse/<key>` |
| `projects` | The project keys to link, with their case as written |

Without the file nothing happens. A file that can't be read as above gives a warning on each insert that changes a
Markdown buffer. `vim.g.jira_config` names a file elsewhere.

## What is left alone

- Code spans and code blocks, fenced or indented.
- Links of every kind, wikilinks, images, reference definitions and anything already in square brackets.
- URLs, in angle brackets or bare.
- HTML tags and blocks, and frontmatter.
- A key that is part of a longer word, name or path: `ABUG-1`, `BUG-1a`, `BUG-1-fix`, `feature/BUG-1`, `BUG-1.txt`.

A key followed by a full stop, colon or closing parenthesis is linked.

## Which lines

Only the lines the insert changed, so keys already in a file stay as they are. One `u` removes the links and keeps what
you typed.

- Moving with the arrow keys during an insert starts a new change in Neovim: only the lines typed after the last move
  are looked at.
- `<C-c>` leaves insert mode without `InsertLeave`, so nothing is linked.
