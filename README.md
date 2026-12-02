# Configuration

My Neovim config for Windows. One config serves two hosts:

- Terminal Neovim (nightly, 0.13+): the full setup, with LSP, completion, debugging, git and UI.
- [VSNeo](https://github.com/knilecrack/VSNeo) in Visual Studio: a small Vim editing set. Visual Studio keeps
  IntelliSense, the debugger and its UI. Neovim handles modes, motions and text editing.

Plugins load in VSNeo only when their spec sets `vsneo = true`.

The config is being rewritten in steps. Sections are filled in as each step lands.

## Prerequisites
- Neovim nightly (0.13+)
- `git`
- `ripgrep`
- `fd`
- A `C` compiler, `tar` and `curl`
- `tree-sitter-cli` 0.26.1+, installed with a package manager, not npm
- The Rust toolchain (`cargo`): blink.cmp's fuzzy matcher is built from source

### Optional
- `lazygit`
- `delta`
- `nu` (Nushell). Formatting Nushell files currently requires `topiary-cli` (`cargo install topiary-cli`)
- [rex](https://www.superlogical.com/) or `wezterm`
- Visual Studio with VSNeo

## Install
1. Clone into `~/.config/nvim`, with `XDG_CONFIG_HOME` set to `~/.config`.
2. Start `nvim`. lazy.nvim installs the plugins on the first run.
3. For VSNeo, set Tools > Options > VSNeo > General > Config directory to this folder. VSNeo reads plugins and
   parsers from `nvim-data` and never installs them, so run the terminal Neovim first.

## Features
Added as each rewrite step lands.

## Development
```pwsh
pwsh scripts/check.ps1
```

Runs `stylua`, a headless start in the terminal and as VSNeo, and the mini.test suites in `tests/`. How the tests
work and how to add one: [tests/README.md](tests/README.md).
