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
  eq((generate.check(root)), {})
  -- A module removed: its page is a leftover.
  vim.fn.delete(root .. "/lua/utils/sample.lua")
  vim.fn.writefile({ "local M = {}", "return M" }, root .. "/lua/utils/other.lua")
  local problems = generate.check(root)
  eq(vim.tbl_contains(problems, "docs/api/sample.md: no page makes it any more"), true)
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
