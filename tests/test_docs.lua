-- Markdown to :help (scripts/docs/vimdoc.lua): tags from GitHub's heading slugs, each construct the docs use, the
-- 78-column wrapping, links between pages, and failures on what it doesn't support.
local vimdoc = dofile("scripts/docs/vimdoc.lua")

local eq = MiniTest.expect.equality

local T = MiniTest.new_set()

---@param markdown string[]
---@param page? string
local function convert(markdown, page)
  return vimdoc.convert(table.concat(markdown, "\n"), { page = page or "sample" })
end

--- A help line with `text` left and `tag` at column 78, as the converter writes headings: built, not typed, so the
--- expected lines can't be off by a space.
local function right(text, tag)
  local marked = "*" .. tag .. "*"
  return text .. (" "):rep(78 - #text - #marked) .. marked
end

--- The error a conversion raises.
local function error_of(markdown)
  local ok, err = pcall(convert, markdown)
  eq(ok, false)
  return err
end

T["slugs and tags follow GitHub's anchors"] = function()
  eq(vimdoc.slug("Opening and switching"), "opening-and-switching")
  eq(vimdoc.slug("`S` and `gs`: the keys"), "s-and-gs-the-keys")
  eq(vimdoc.slug("C++ / C# projects"), "c--c-projects")
  eq(vimdoc.tag("solution-view", "What it reads"), "config-solution-view-what-it-reads")
  eq(vimdoc.page_of("features/xml.md"), "xml")
  eq(vimdoc.page_of("README.md"), "index")
end

T["a page: title, headings with tags, a paragraph, a list, code"] = function()
  local result = convert {
    "# Sample page",
    "",
    "## Usage",
    "",
    "Open it with `<leader>e`, then press **S** to switch.",
    "",
    "- first item",
    "- second item, long enough that it has to wrap onto a second line at the seventy-eighth column",
    "  - nested",
    "1. one",
    "",
    "### Settings",
    "",
    "```lua",
    "vim.g.x = 1",
    "",
    "print(vim.g.x)",
    "```",
  }
  eq(result.lines, {
    "*config-sample.txt*" .. (" "):rep(78 - #"*config-sample.txt*" - #"Sample page") .. "Sample page",
    "",
    right("Sample page", "config-sample"),
    "",
    ("="):rep(78),
    right("Usage", "config-sample-usage"),
    "",
    "Open it with `<leader>e`, then press S to switch.",
    "",
    "- first item",
    "- second item, long enough that it has to wrap onto a second line at the",
    "  seventy-eighth column",
    "    - nested",
    "1. one",
    "",
    ("-"):rep(78),
    right("Settings", "config-sample-settings"),
    "",
    ">lua",
    "    vim.g.x = 1",
    "",
    "    print(vim.g.x)",
    "<",
    "",
    "vim:tw=78:ts=8:noet:ft=help:norl:",
  })
  eq(result.tags, { "config-sample", "config-sample-usage", "config-sample-settings" })
end

T["a code span is never split across lines"] = function()
  local result = convert {
    "# T",
    "",
    "Some words that push the span to the end of the line, then `nu scripts/check.nu --help` lists the options.",
  }
  local text = table.concat(result.lines, "\n")
  eq(text:find("`nu scripts/check.nu --help`", 1, true) ~= nil, true)
end

T["tables: padded columns, a rule under the header, | inside code kept"] = function()
  local result = convert {
    "# T",
    "",
    "| Key | Does |",
    "| --- | --- |",
    "| `S` | switch views |",
    "| `a | b` | a bar in code |",
  }
  eq(vim.list_slice(result.lines, 5, 8), {
    "Key      Does",
    "-------  -------------",
    "`S`      switch views",
    "`a | b`  a bar in code",
  })
end

T["a table wider than the page: cells wrap, no line passes 78 columns"] = function()
  local long = ("word "):rep(30)
  local result = convert { "# T", "", "| Name | Text |", "| --- | --- |", "| short | " .. long .. "|" }
  for _, line in ipairs(result.lines) do
    eq({ line, vim.fn.strdisplaywidth(line) <= 78 }, { line, true })
  end
  eq(#result.lines > 8, true)
end

T["links: to a page, a heading, the same page, and the web"] = function()
  local result = convert({
    "# Links",
    "",
    "See [the view](solution-view.md), [its keys](solution-view.md#opening-and-switching),",
    "[below](#usage) and [Neovim](https://neovim.io).",
    "",
    "## Usage",
  }, "links")
  -- The paragraph's words, whatever the wrapping.
  local paragraph = {}
  for l = 5, #result.lines do
    if result.lines[l] == "" then
      break
    end
    table.insert(paragraph, result.lines[l])
  end
  eq(
    table.concat(paragraph, " "),
    "See the view |config-solution-view|, its keys |config-solution-view-opening-and-switching|, below "
      .. "|config-links-usage| and Neovim (https://neovim.io)."
  )
  eq(
    vim.tbl_map(function(l)
      return l.tag
    end, result.links),
    { "config-solution-view", "config-solution-view-opening-and-switching", "config-links-usage" }
  )
end

T["unsupported Markdown fails with the page and line"] = function()
  eq(error_of({ "# T", "", "<details>x</details>" }):match("^sample%.md:3: HTML") ~= nil, true)
  eq(error_of { "# T", "", "#### Deep" }, "sample.md:3: headings go to ### at most")
  eq(error_of { "# T", "", "> quoted" }, "sample.md:3: block quotes aren't supported in docs")
  eq(error_of { "# T", "", "```", "x" }, "sample.md:3: code block not closed")
  eq(error_of { "No title" }, "sample.md:1: a page starts with a # title")
  eq(error_of({ "# T", "", "| a | b |", "| --- | --- |", "| 1 |" }):match("table row has 1 cells") ~= nil, true)
  eq(error_of { "# T", "", "## Same", "", "## Same" }, "sample.md:5: two headings make the same tag config-sample-same")
end

T["generate"] = MiniTest.new_set()

local generate = dofile("scripts/docs/generate.lua")

--- A docs tree in a temporary folder: docs/README.md linking into docs/features/a.md.
---@return string root
local function docs_tree()
  local root = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(root .. "/docs/features", "p")
  vim.fn.writefile({ "# Index", "", "See [a's usage](features/a.md#usage)." }, root .. "/docs/README.md")
  vim.fn.writefile({ "# A", "", "## Usage", "", "Back to [the index](../README.md)." }, root .. "/docs/features/a.md")
  return root
end

T["generate"]["a help file per page and doc/tags; links between pages resolve"] = function()
  local root = docs_tree()
  local build = generate.build(root)
  eq(build.errors, {})
  eq(
    vim.tbl_keys(build.files),
    vim.tbl_keys { ["doc/config-index.txt"] = 1, ["doc/config-a.txt"] = 1, ["doc/tags"] = 1 }
  )
  eq(build.files["doc/tags"], {
    "config-a\tconfig-a.txt\t/*config-a*",
    "config-a-usage\tconfig-a.txt\t/*config-a-usage*",
    "config-index\tconfig-index.txt\t/*config-index*",
  })
  vim.fn.delete(root, "rf")
end

T["generate"]["a link to no heading, and two pages with one name, are errors"] = function()
  local root = docs_tree()
  vim.fn.writefile({ "# Index", "", "See [nowhere](features/a.md#gone)." }, root .. "/docs/README.md")
  vim.fn.writefile({ "# Another A" }, root .. "/docs/a.md")
  local errors = generate.build(root).errors
  vim.fn.delete(root, "rf")
  eq(errors, {
    -- Pages are read in sorted order: docs/a.md comes first.
    "docs/a.md and docs/features/a.md both make the page config-a",
    "docs/README.md:3: links to config-a-gone, which no page defines",
  })
end

T["generate"]["check finds missing, stale and leftover files; write makes it current"] = function()
  local root = docs_tree()
  eq(generate.check(root), { "doc/config-a.txt: missing", "doc/config-index.txt: missing", "doc/tags: missing" })
  local errors, written, removed = generate.write(root)
  eq({ errors, #written, removed }, { {}, 3, {} })
  eq(generate.check(root), {})
  -- A page edited, one removed: stale, and a help file no page makes.
  vim.fn.writefile({ "# Index", "", "Changed, and no links." }, root .. "/docs/README.md")
  vim.fn.delete(root .. "/docs/features/a.md")
  eq(
    generate.check(root),
    { "doc/config-index.txt: stale", "doc/tags: stale", "doc/config-a.txt: no page makes it any more" }
  )
  generate.write(root)
  eq(generate.check(root), {})
  eq(vim.uv.fs_stat(root .. "/doc/config-a.txt"), nil)
  -- A file checked out with CRLF is still current.
  local path = root .. "/doc/config-index.txt"
  local f = assert(io.open(path, "rb"))
  local text = f:read("*a"):gsub("\n", "\r\n")
  f:close()
  f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
  eq(generate.check(root), {})
  vim.fn.delete(root, "rf")
end

T["generate"]["write writes nothing when a page is broken"] = function()
  local root = docs_tree()
  vim.fn.writefile({ "# Index", "", "> a quote" }, root .. "/docs/README.md")
  local errors, written = generate.write(root)
  -- The quote, and a.md's link to the index, whose page now fails.
  eq(errors[1], "docs/README.md:3: block quotes aren't supported in docs")
  eq(errors[2], "docs/features/a.md:5: links to config-index, which no page defines")
  eq(written, {})
  eq((vim.uv.fs_stat(root .. "/doc")), nil)
  vim.fn.delete(root, "rf")
end

T["api"] = MiniTest.new_set()

local api = dofile("scripts/docs/api.lua")

T["api"]["types with spaces inside brackets, and fun(...): T"] = function()
  eq({ api.split_type("fun(a: string): integer the rest") }, { "fun(a: string): integer", "the rest" })
  eq({ api.split_type("table<string, integer> by name") }, { "table<string, integer>", "by name" })
  eq({ api.split_type("{ a: string, b?: integer }") }, { "{ a: string, b?: integer }", "" })
  eq({ api.split_type("string? err") }, { "string?", "err" })
end

--- A module in a temporary repo: lua/utils/sample.lua.
---@return string root
local function sample_module()
  local root = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(root .. "/lua/utils", "p")
  vim.fn.writefile({
    "-- A sample module: what it is for.",
    "--",
    "-- Second paragraph of the introduction.",
    "",
    "local M = {}",
    "",
    "-- How long to wait, in ms.",
    "M.wait = 200",
    "",
    '---@alias sample.Kind "a"|"b"',
    "",
    "--- A thing.",
    "---@class sample.Thing",
    "---@field name string its name",
    "---@field kind sample.Kind",
    "",
    "--- Reads <CR> and *proj. Not `a and false or nil`:",
    "--- that idiom gives nil.",
    "---@param path string where",
    "---@param on_done fun(ok: boolean): nil called once",
    "---@return sample.Thing? thing, string? err",
    "function M.read(path, on_done) end",
    "",
    "--- Internal: why it exists.",
    "local function helper(x) end",
    "",
    "local function bare() end",
    "",
    "return M",
  }, root .. "/lua/utils/sample.lua")
  return root
end

T["api"]["a module's page: intro, public and internal functions, values, types; undocumented listed"] = function()
  local root = sample_module()
  local lines, undocumented = api.page(api.read(root, "lua/utils/sample.lua"))
  local text = table.concat(lines, "\n")
  vim.fn.delete(root, "rf")
  eq(lines[1], "# `utils.sample`")
  eq(text:find("A sample module: what it is for.\n\nSecond paragraph of the introduction.", 1, true) ~= nil, true)
  -- Sections in order, each entry under its own heading.
  local order = {}
  for _, l in ipairs(lines) do
    if l:match("^##") then
      table.insert(order, l)
    end
  end
  eq(order, {
    "## Public functions",
    "### `read`",
    "## Internal functions",
    "### `helper`",
    "### `bare`",
    "## Settings and values",
    "### `wait`",
    "## Types",
    "### `sample.Kind`",
    "### `sample.Thing`",
  })
  -- The signature under the heading, so the heading's tag stays short.
  eq(text:find("### `read`\n\n`sample.read(path, on_done)`", 1, true) ~= nil, true)
  -- Comment text escaped for Markdown, code kept; the parameter table and both returns.
  eq(text:find("Reads \\<CR> and \\*proj. Not `a and false or nil`: that idiom gives nil.", 1, true) ~= nil, true)
  eq(text:find("| `on_done` | `fun(ok: boolean): nil` | called once |", 1, true) ~= nil, true)
  eq(text:find("- Returns `sample.Thing?`: thing\n- Returns `string?`: err", 1, true) ~= nil, true)
  eq(text:find("Default: `200`", 1, true) ~= nil, true)
  eq(text:find('One of: `"a"|"b"`.', 1, true) ~= nil, true)
  eq(text:find("| `name` | `string` | its name |", 1, true) ~= nil, true)
  eq(undocumented, { "lua/utils/sample.lua:27 bare" })
end

T["api"]["a module that returns another table: its functions are the public ones"] = function()
  local root = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(root .. "/lua/utils/dataflow", "p")
  vim.fn.writefile({
    "-- Rules.",
    "local R = {}",
    "--- The rule.",
    "function R.body(node) end",
    "--- A helper.",
    "local function pure(x) end",
    "return R",
  }, root .. "/lua/utils/dataflow/lang.lua")
  local module = api.read(root, "lua/utils/dataflow/lang.lua")
  vim.fn.delete(root, "rf")
  eq(module.name, "utils.dataflow.lang")
  eq(
    vim.tbl_map(function(e)
      return { e.name, e.public }
    end, module.entries),
    { { "lang.body", true }, { "pure", false } }
  )
end

T["api"]["the generator writes the page as Markdown and :help, and checks it like the rest"] = function()
  local root = sample_module()
  local build = generate.build(root)
  eq(build.errors, {})
  eq(build.notes, { "lua/utils/sample.lua:27 bare: no description" })
  eq(build.files["docs/api/sample.md"] ~= nil, true)
  -- The index: :help config-api, a row per module linking to its page.
  eq(build.files["docs/api.md"][1], "# Code reference")
  eq(
    vim.tbl_contains(
      build.files["docs/api.md"],
      "| [`utils.sample`](api/sample.md) | A sample module: what it is for. |"
    ),
    true
  )
  eq(build.files["doc/tags"][1]:match("^config%-api\t") ~= nil, true)
  eq(build.files["doc/config-api-sample.txt"][1]:match("^%*config%-api%-sample%.txt%*") ~= nil, true)
  generate.write(root)
  -- Written and current, but a function with no description still fails the check.
  eq(generate.check(root), { "lua/utils/sample.lua:27 bare: no description" })
  -- A module removed: its page is a leftover.
  vim.fn.delete(root .. "/lua/utils/sample.lua")
  vim.fn.writefile({ "local M = {}", "return M" }, root .. "/lua/utils/other.lua")
  local problems = generate.check(root)
  eq(vim.tbl_contains(problems, "docs/api/sample.md: no page makes it any more"), true)
  vim.fn.delete(root, "rf")
end

T["keymaps"] = MiniTest.new_set()

local keymaps = dofile("scripts/docs/keymaps.lua")

--- A small config in a temporary folder: an init.lua that sets keys directly, through a local helper, and as VSNeo
--- only; one it removes again, one for a single buffer, and one for two modes.
---@return string root
local function config_tree()
  local root = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(root, "p")
  vim.fn.writefile({
    'vim.keymap.set("n", "<leader>a", "x", { desc = "Alpha" })',
    "local function helper(lhs, desc)",
    '  vim.keymap.set("n", lhs, "x", { desc = desc })',
    "end",
    'helper("<leader>b", "Beta")',
    'helper("<leader>c", "Gamma")',
    'vim.keymap.set("n", "<leader>gone", "x", { desc = "Gone" })',
    'vim.keymap.del("n", "<leader>gone")',
    'vim.keymap.set("n", "<leader>buf", "x", { desc = "Buffer", buffer = true })',
    'vim.keymap.set({ "n", "x" }, "<leader>m", "x", { desc = "Two modes" })',
    'if vim.g.vsneo then vim.keymap.set("n", "<leader>v", "x", { desc = "Only VSNeo" }) end',
  }, root .. "/init.lua")
  return root
end

--- "mode lhs file:line" of each key, for a short comparison.
---@param rows docs.Keymap[]
---@return string[]
local function summary(rows)
  local out = vim.tbl_map(function(row)
    return ("%s %s %s:%s"):format(row.mode, row.lhs, row.file, row.line)
  end, rows)
  table.sort(out)
  return out
end

T["keymaps"]["each host's global keys, with the line that sets them; removed and buffer-local keys left out"] = function()
  local root = config_tree()
  local found, errors = keymaps.collect(root)
  vim.fn.delete(root, "rf")
  eq(errors, {})
  -- A key a local helper sets is placed at the line that calls the helper, not at the helper's own line.
  eq(summary(found.terminal), {
    "n <leader>a init.lua:1",
    "n <leader>b init.lua:5",
    "n <leader>c init.lua:6",
    "n <leader>m init.lua:10",
    "x <leader>m init.lua:10",
  })
  eq(summary(found.vsneo), {
    "n <leader>a init.lua:1",
    "n <leader>b init.lua:5",
    "n <leader>c init.lua:6",
    "n <leader>m init.lua:10",
    "n <leader>v init.lua:11",
    "x <leader>m init.lua:10",
  })
end

T["keymaps"]["a config that fails to start is an error naming the host"] = function()
  local root = config_tree()
  vim.fn.writefile({ 'error("broken")' }, root .. "/init.lua")
  local _, errors = keymaps.collect(root)
  vim.fn.delete(root, "rf")
  eq(#errors, 2)
  eq(errors[1]:match("^keymaps: the config did not start cleanly as terminal") ~= nil, true)
  eq(errors[2]:match("as vsneo") ~= nil, true)
end

T["keymaps"]["the VSNeo child stubs the vsneo API, so a config calling it at start loads"] = function()
  local root = config_tree()
  vim.fn.writefile(
    { 'if vim.g.vsneo then vsneo.cmd("Edit.Find") vim.cmd("Vsc Edit.Find") end' },
    root .. "/init.lua",
    "a"
  )
  local found, errors = keymaps.collect(root)
  vim.fn.delete(root, "rf")
  eq(errors, {})
  eq(#found.vsneo, 6)
end

T["keymaps"]["a plugin given keys in two spec files is an error, said once for both hosts"] = function()
  local root = config_tree()
  vim.fn.mkdir(root .. "/lua/plugins", "p")
  for _, name in ipairs { "b", "a" } do
    vim.fn.writefile(
      { ('return { "someone/thing.nvim", keys = { { "<leader>%s", "x", desc = "%s" } } }'):format(name, name) },
      root .. "/lua/plugins/" .. name .. ".lua"
    )
  end
  -- A stand-in for lazy.nvim with the one plugin, so the child reads the spec files.
  vim.fn.writefile({
    "return { plugins = function() return { { name = 'thing.nvim', _ = { handlers = { keys = {} } } } } end }",
  }, root .. "/lua/lazy.lua")
  local _, errors = keymaps.collect(root)
  vim.fn.delete(root, "rf")
  eq(errors, {
    "keymaps: thing.nvim declares keys in lua/plugins/a.lua and lua/plugins/b.lua; give them in one file, so the "
      .. "cheat sheet can say where each is set",
  })
end

T["keymaps"]["a key with a backtick is an error"] = function()
  local _, errors = keymaps.page {
    terminal = { { mode = "n", lhs = "<leader>`", desc = "Mark", file = "init.lua", line = 1 } },
    vsneo = {},
  }
  eq(errors, { "keymaps: init.lua sets <leader>`, and a key with a backtick can't be shown in the cheat sheet" })
end

T["keymaps"]["the page: a table per mode and file, rows in the order the file sets them, bars escaped"] = function()
  local lines, errors = keymaps.page {
    terminal = {
      { mode = "n", lhs = "<leader>|", desc = "Split", file = "lua/user/a.lua", line = 3 },
      { mode = "n", lhs = "<leader>x", desc = "Uses `<cword>` | or", file = "lua/user/a.lua", line = 1 },
      { mode = "n", lhs = "s", desc = "Flash", file = "lua/plugins/flash.lua" },
      { mode = "i", lhs = "<C-y>", desc = "Accept", file = "lua/user/a.lua", line = 9 },
    },
    vsneo = {},
  }
  eq(errors, {})
  eq(vim.list_slice(lines, 7, #lines), {
    "## Terminal",
    "",
    "### Terminal, normal mode",
    "",
    "Set in `lua/plugins/flash.lua`:",
    "",
    "| Key | What it does |",
    "| --- | --- |",
    "| `s` | Flash |",
    "",
    "Set in `lua/user/a.lua`:",
    "",
    "| Key | What it does |",
    "| --- | --- |",
    "| `<leader>x` | Uses `<cword>` \\| or |",
    "| `<leader>\\|` | Split |",
    "",
    "### Terminal, insert mode",
    "",
    "Set in `lua/user/a.lua`:",
    "",
    "| Key | What it does |",
    "| --- | --- |",
    "| `<C-y>` | Accept |",
    "",
    "## VSNeo",
  })
end

T["keymaps"]["a mode the cheat sheet has no name for is an error"] = function()
  local _, errors = keymaps.page { terminal = { { mode = "l", lhs = "a", file = "init.lua", line = 1 } }, vsneo = {} }
  eq(errors, { "keymaps: init.lua sets a in mode 'l', which the cheat sheet has no name for" })
end

T["keymaps"]["the generator writes the cheat sheet as Markdown and :help, and checks it"] = function()
  local root = config_tree()
  local build = generate.build(root)
  eq(build.errors, {})
  eq(build.files["docs/keymaps.md"][1], "# Keymaps")
  eq(vim.tbl_contains(build.files["docs/keymaps.md"], "### VSNeo, normal mode"), true)
  eq(build.files["doc/config-keymaps.txt"][1]:match("^%*config%-keymaps%.txt%*") ~= nil, true)
  eq(build.files["doc/tags"][1]:match("^config%-keymaps\t") ~= nil, true)
  generate.write(root)
  eq((generate.check(root)), {})
  -- A comment shifts every key's line but changes no key, so the page is still current.
  local init = vim.fn.readfile(root .. "/init.lua")
  table.insert(init, 1, "-- a comment above every key")
  vim.fn.writefile(init, root .. "/init.lua")
  eq((generate.check(root)), {})
  -- A key added to the config makes the committed page stale.
  vim.fn.writefile({ 'vim.keymap.set("n", "<leader>z", "x", { desc = "Zeta" })' }, root .. "/init.lua", "a")
  eq((generate.check(root)), { "doc/config-keymaps.txt: stale", "docs/keymaps.md: stale" })
  -- A tree without an init.lua is not a config: no cheat sheet, and no child is started.
  vim.fn.delete(root .. "/init.lua")
  eq(generate.build(root).files["docs/keymaps.md"], nil)
  vim.fn.delete(root, "rf")
end

T[":help finds the generated tags"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/doc", "p")
  local result = convert({ "# Sample page", "", "## Usage", "", "Text." }, "sample")
  vim.fn.writefile(result.lines, dir .. "/doc/config-sample.txt")
  local child = MiniTest.new_child_neovim()
  child.restart { "-u", "NONE" }
  local got = child.lua(
    [[
    local dir = ...
    vim.opt.rtp:append(dir)
    vim.cmd.helptags(dir .. "/doc")
    vim.cmd.help("config-sample-usage")
    return { file = vim.fs.basename(vim.api.nvim_buf_get_name(0)), line = vim.api.nvim_get_current_line() }
  ]],
    { dir }
  )
  child.stop()
  vim.fn.delete(dir, "rf")
  eq(got, { file = "config-sample.txt", line = right("Usage", "config-sample-usage") })
end

return T
