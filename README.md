# Configuration

My Neovim config for Windows. One config serves two hosts:

- Terminal Neovim (nightly, 0.13+): the full setup, with LSP, completion, debugging, git and UI.
- [VSNeo](https://github.com/knilecrack/VSNeo) in Visual Studio: a small Vim editing set. Visual Studio keeps
  IntelliSense, the debugger and its UI. Neovim handles modes, motions and text editing.

Plugins load in VSNeo only when their spec sets `vsneo = true`.

The documentation is in [docs/README.md](docs/README.md), and in Neovim with `:help config-index`: the layout, each
feature, the keymaps and a reference for the code.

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
- The explorer shows a Visual Studio solution as Solution Explorer does ([slnview.nvim](https://github.com/JustBarnt/slnview.nvim)): [docs/solution-view.md](docs/solution-view.md)
- Focus mode ([throughline.nvim](https://github.com/JustBarnt/throughline.nvim)) fades the code outside the data flow of the value under the cursor: [docs/features/focus.md](docs/features/focus.md)
- Compilation databases and toolchains for clangd, from CMake or from `.vcxproj` projects:
  [docs/features/clangd.md](docs/features/clangd.md), [docs/features/vcxproj.md](docs/features/vcxproj.md)
- Overseer tasks for CMake presets, MSBuild and git: [docs/features/tasks.md](docs/features/tasks.md)
- XML schemas, qmlls, Notepad++ line numbers and JSON schemas: [docs/features/xml.md](docs/features/xml.md),
  [docs/features/qml.md](docs/features/qml.md), [docs/features/npp.md](docs/features/npp.md),
  [docs/features/json.md](docs/features/json.md)

Every mapping is in [docs/keymaps.md](docs/keymaps.md). How the config is laid out: [docs/layout.md](docs/layout.md).

## Development
```pwsh
pwsh scripts/check.ps1
```

Runs `stylua`, a headless start in the terminal and as VSNeo, the documentation check, and the mini.test suites in
`tests/`. What each check does: [docs/layout.md](docs/layout.md#checking-a-change). How the tests work and how to add
one: [tests/README.md](tests/README.md).
