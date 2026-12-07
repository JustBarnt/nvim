# Notepad++ line numbers

Notepad++ ends a line at every lone CR as well as at CRLF and LF, so in a log with lone CRs its line numbers run ahead
of Neovim's; this maps between the two without changing the buffer. Use it to go to the line a support technician
named from Notepad++, or to tell them which line you are on.

The terminal only, and only for `.log` files (`:NppLine` also works in any other file).

Code: [`utils.npp`](../api/npp.md) (`lua/utils/npp.lua`), and the statusline item in
[`utils.statusline`](../api/statusline.md).

## Keys and commands

| Key or command | What it does |
| --- | --- |
| `{count}gL` | Go to Notepad++ line `{count}`, in a `.log` buffer |
| `gL` | Show the cursor's Notepad++ line |
| `<leader>j` | Ask for a Notepad++ line and go to it, in a `.log` buffer |
| `:NppLine {n}` | Go to Notepad++ line `n` |
| `:NppLine` | Show the cursor's Notepad++ line |

`gL` and `<leader>j` exist only in `.log` buffers. The jump is put in the jumplist, so `<C-o>` comes back. It lands on
the column where that Notepad++ line starts inside the buffer line.

```vim
:NppLine 48213
```

## The statusline

In a log whose lines differ from Notepad++'s, the statusline shows `Npp 48213`, the cursor's Notepad++ line. While the
file is being indexed it shows `Npp …`. A log without lone CRs shows nothing: its lines already agree.

## How it knows

When a `.log` file is read, ripgrep looks for every CR not followed by LF in the file on disk, in the background.
Neovim never scans the text, as logs run to several GB. The result is a sorted list of the lines that hold one, and
both directions are worked out from it. It is made again when the file is written.

`rg` must be on `PATH`. When it can't run, or fails, a warning says why and the statusline item stays empty.

- The numbers come from the file, not the buffer: with unsaved changes the commands say so and do nothing, and the
  statusline item is empty.
- `:NppLine` in a file that isn't a `.log` indexes it first, then runs.
- In a file with some LF-only lines Neovim keeps the CR of a CRLF line at the end of the line; that one ends the line
  in Notepad++ too, so it isn't counted as lone.

## Settings

Values on the module, set from Lua before a log is read, or with `:lua` for one session.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.npp.rg_args` | `--no-config --pcre2 --multiline --text --only-matching --line-number --no-filename` | ripgrep's arguments, before the pattern `\r(?!\n)` and the path. `--text` keeps raw bytes in a log from stopping it |

```vim
:lua print(vim.inspect(require("utils.npp").rg_args))
```
