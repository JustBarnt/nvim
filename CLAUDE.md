# Neovim config

One config for two hosts on Windows:

- **Terminal Neovim** (nightly, 0.13+): the full config.
- **VSNeo**: a Visual Studio extension that runs headless Neovim and sources this same
  `init.lua` (Visual Studio's Config directory setting points here). `vim.g.vsneo` is set
  before `init.lua` runs. VSNeo's rules for configs: `D:\Personal\Github\VSNeo\docs\options.md`
  ("Using your Neovim config").

A rewrite is in progress, in steps. Plan, plugin picks and step notes:
https://claude.ai/artifact/7qftLHYET4nCY8D8Y1hnh9. Read it before starting a step.

Documentation: `docs/README.md` is its index (`:help config-index`). The pages in `docs/` are written by hand, except
`docs/keymaps.md` and `docs/api/`, which `scripts/docs.lua` generates with `doc/`. After a change to a mapping or to
a function's comment, `pwsh scripts/check.ps1 -Only docs -Fix` writes them, and a change to a feature updates its
page.

## VSNeo rules

- Plugins load in VSNeo only when opted in: `vsneo = true` on the spec, enforced by
  lazy.nvim's `defaults.cond`. The cond applies to dependencies too, so a VSNeo plugin's
  dependencies need `vsneo = true` as well.
- Code that runs in both hosts uses only Neovim's built-in API (`vim.keymap.set`, not
  `Snacks.keymap`). Plugin globals don't exist in VSNeo.
- The `vsneo.*` Lua API exists only inside VSNeo. Code that calls it is guarded by
  `vim.g.vsneo` and can't be checked headless.
- Keep out of VSNeo: LSP, formatters, DAP, completion, autopairs, UI plugins, session and
  root plugins. Visual Studio owns files, rendering, insert mode and the debugger.
- VSNeo shares `nvim-data`. In VSNeo, never install anything (Treesitter parsers, Mason
  packages); only read what the terminal installed.

## Code style

- Lua formatted by stylua with `.stylua.toml`.
- Comments say why, not what.
- Prefer public APIs. A private one (`vim._*`) gets a comment naming it, so a nightly
  break is easy to find.

## Verify a change

Run all of these before saying a change works, and report which ones passed:

```pwsh
pwsh scripts/check.ps1
```

It runs `stylua --check .`, a headless start in the terminal and as VSNeo (`g:vsneo` set; any output is a
failure), then the tests. Every check uses the tests' data folders in `.tests/xdg` with `NVIM_CONFIG_TEST=1`, so it
never installs plugins or parsers into the real data folders. `-File clangd,vcxproj` and `-Filter <text>` run only
some tests (`Get-Help scripts/check.ps1 -Full`); `scripts/check.nu` wraps it for Nushell. Tests alone, from the repo
root:

```pwsh
nvim --headless --noplugin -u tests/minit.lua -c "lua MiniTest.run()"
```

- Tests use mini.test with a child Neovim per case (`tests/test_*.lua`, helpers in `tests/helpers.lua`). Test data
  lives in the git-ignored `.tests/` folder, never in the real data folders.
- VSNeo behavior can't be tested here. Say so, and list what Brent should check in Visual
  Studio (`:VSNeoInfo`, `:messages`).

## Don't

- Don't update `lazy-lock.json`, or run `:Lazy update`/`sync`, unless asked.
- Don't add plugins that aren't in the plan doc's Keep list without asking.
