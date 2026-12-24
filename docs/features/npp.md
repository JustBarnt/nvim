# Notepad++ line numbers

Notepad++ ends a line at every lone CR as well as at CRLF and LF, so in a log with lone CRs its line numbers run ahead
of Neovim's. [npp-lines.nvim](https://github.com/justbarnt/npp-lines.nvim) maps between the two without changing the
buffer; `:h npplines` has its commands, options and Lua API.

The terminal only, and only for `.log` files (`:NppLine` also works in any other file).

The config's part: `lua/plugins/ui/npp-lines.lua` loads it and maps the keys, and the statusline item is in
[`utils.statusline`](../api/statusline.md).

## Keys

| Key | What it does |
| --- | --- |
| `{count}gL` | Go to Notepad++ line `{count}`, in a `.log` buffer |
| `gL` | Show the cursor's Notepad++ line |
| `<leader>j` | Ask for a Notepad++ line and go to it, in a `.log` buffer |

## The statusline

In a log whose lines differ from Notepad++'s, the statusline shows `Npp 48213`, the cursor's Notepad++ line. While the
file is being indexed it shows `Npp …`. A log without lone CRs shows nothing: its lines already agree.
