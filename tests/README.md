# Tests

The tests use [mini.test](https://github.com/nvim-mini/mini.nvim/blob/main/readmes/mini-test.md). Each test starts a
separate Neovim (a child), loads this config in it, and checks the result from the outside. Full reference:
`:h mini.test`, or `.tests/deps/mini.nvim/doc/mini-test.txt` after the first run.

## Running

`scripts/check.ps1` runs them, from any folder; `scripts/check.nu` is the same from Nushell. `Get-Help
scripts/check.ps1 -Full` or `nu scripts/check.nu --help` lists every option.

```pwsh
pwsh scripts/check.ps1                                # every check: formatting, both hosts' start, all tests
pwsh scripts/check.ps1 -File clangd,vcxproj           # only these test files
pwsh scripts/check.ps1 -File clangd -Filter check_dir # only cases whose name contains check_dir
pwsh scripts/check.ps1 -File statusline -Jobs 1       # one Neovim, each case printed as it runs
```

The test files run side by side: `tests/run.lua` starts one Neovim per file, 8 at a time (`-Jobs`). A file that passes prints
its row of results when it finishes; one that fails prints mini.test's whole report. A summary ends the run. The longest files start first, by the times it keeps in
`.tests/timings.json`. Each running file gets its own state folder (`.tests/xdg/state-<n>`). A file that runs longer
than 3 minutes is stopped and reported as timed out. `-Jobs 1` runs every file in one Neovim instead, as
`tests/minit.lua` alone does.

```nu
nu scripts/check.nu --file clangd --filter check_dir
use scripts/check.nu; check --file clangd             # as a command in the shell
```

The script also gives the tests the PHP parser from your real data folder (read only), which a bare run lacks. Without
it, from the repo root:

```pwsh
nvim --headless --noplugin -u tests/minit.lua -c "lua MiniTest.run()"
```

Without `--headless`, the results open in a floating window instead of printing.

## Reading the output

```
tests/test_startup.lua: oooo

Fails (0) and Notes (0)
```

Each character is one test: `o` passed, `x` failed. Failures are listed under `Fails` with the expected and actual
values. A failing run exits with code 1.

## How the files fit together

- `minit.lua` sets up the test run. It clones mini.nvim into `.tests/` on the first run and isolates the data, state
  and cache folders in `.tests/xdg/`, so a test run never touches the plugins or lockfile of the Neovim you use.
  Children inherit that environment.
- `helpers.lua` has shared helpers. `H.start(child)` starts a child and sources `init.lua` the way VSNeo does, after
  startup. `H.start(child, { vsneo = true })` also sets `g:vsneo` and stubs the `vsneo` API first.
- `test_*.lua` files hold the tests. mini.test runs every `tests/**/test_*.lua` file.
- `fixtures/` holds local plugins that tests load with lazy.nvim's `dir =`, so no test needs to download a plugin.

## Parts of a test file

```lua
local H = dofile("tests/helpers.lua")
local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_once = function() end, -- before the first test in this set
    pre_case = function() end, -- before each test
    post_once = child.stop, -- after the last test
  },
}

T["descriptive name"] = function()
  H.start(child)
  eq(child.lua_get("vim.o.shiftwidth"), 2)
end

return T
```

- A **set** (`MiniTest.new_set`) is a table of tests plus hooks. The file must return it.
- A **case** is a function in the set. Its key is the name shown on failure.
- The **child** is the separate Neovim. Talk to it with:
  - `child.lua(code, args)`: run Lua in the child. `...` in the code receives `args`.
  - `child.lua_get(expr)`: evaluate a Lua expression in the child and get its value back.
  - `child.cmd_capture(cmd)`: run an Ex command and get its output, for example `:messages`.
  - `child.type_keys(keys)`: type keys, for testing mappings.
  - `child.restart(args)`: start a fresh child. `H.start` does this, so each test begins clean.
- **Expectations** fail the test when they don't hold: `MiniTest.expect.equality(a, b)`,
  `MiniTest.expect.no_equality(a, b)`, `MiniTest.expect.error(fn)`.

## Adding a test

1. Add a case to the matching `test_*.lua` file, or create a new `tests/test_<area>.lua` that returns a set.
2. Start the child with `H.start(child)` (terminal) or `H.start(child, { vsneo = true })` (VSNeo).
3. Read state with `child.lua_get` and compare with `eq`.
4. Run the file on its own, then `pwsh scripts/check.ps1`.

What is worth testing here: the helpers in `lua/user/` and `lua/utils/`, which plugins load in each host, and that
keymaps exist with descriptions. Plugin internals are tested by their authors.
