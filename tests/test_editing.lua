local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local vsneo_plugins = {
  "nvim-surround",
  "nvim-treesitter",
  "nvim-treesitter-textobjects",
  "sort.nvim",
  "ts-comments.nvim",
}

local T = MiniTest.new_set {
  hooks = {
    pre_once = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

--- Plugins whose cond allows them in this host, loaded yet or not (sort.nvim waits for :Sort), sorted.
local function enabled_plugins()
  local names = child.lua_get([[
    vim.tbl_map(function(p) return p.name end, vim.tbl_filter(function(p)
      return p._.cond ~= false and p.name ~= "lazy.nvim"
    end, require("lazy").plugins()))
  ]])
  table.sort(names)
  return names
end

T["vsneo enables exactly the five vsneo plugins"] = function()
  H.start(child, { vsneo = true })
  eq(enabled_plugins(), vsneo_plugins)
end

T["terminal enables the vsneo plugins and the terminal-only editing ones"] = function()
  H.start(child)
  -- Other steps add more terminal plugins, so this checks inclusion, not the exact list.
  local enabled = enabled_plugins()
  local expected = vim.list_extend(vim.deepcopy(vsneo_plugins), { "flash.nvim", "guess-indent.nvim", "nvim-autopairs" })
  local missing = vim.tbl_filter(function(name)
    return not vim.list_contains(enabled, name)
  end, expected)
  eq(missing, {})
end

T["treesitter autocmds only in the terminal"] = MiniTest.new_set {
  parametrize = { { "terminal" }, { "vsneo" } },
}

T["treesitter autocmds only in the terminal"]["highlight group"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  -- In VSNeo the group is never created, and nvim_get_autocmds raises on an unknown group.
  local count = child.lua_get([[
    (function()
      local ok, cmds = pcall(vim.api.nvim_get_autocmds, { group = "barnt/treesitter" })
      return ok and #cmds or 0
    end)()
  ]])
  eq(count, host == "vsneo" and 0 or 1)
end

-- Treesitter's background parse gives up after 'redrawtime' in total, and a file whose parse takes longer is never
-- highlighted. Checked on screen: asking Treesitter for the captures at a position parses on the spot, so it finds them
-- even when nothing is drawn.
T["a large xml file gets highlighted"] = function()
  H.start(child)
  child.lua("vim.opt.rtp:append(...)", { vim.env.NVIM_TEST_PARSERS or "" })
  child.lua("vim.o.lines = 20; vim.o.columns = 100")
  local path = vim.fn.tempname() .. ".xml"
  local lines = { "<root>" }
  -- About 11 MB, as Brent's largest files: its parse takes longer than the 2 s 'redrawtime' default (6 MB didn't).
  for i = 1, 24000 do
    vim.list_extend(lines, {
      '  <record id="' .. i .. '" type="entry" status="active">',
      "    <name>Record number " .. i .. " with some text</name>",
      '    <value unit="ms" precision="2">' .. i .. "</value>",
      "    <items>",
      '      <item key="a">first item of ' .. i .. "</item>",
      '      <item key="b">second item of ' .. i .. "</item>",
      '      <item key="c"><![CDATA[raw <data> ' .. i .. "]]></item>",
      "    </items>",
      "    <!-- a comment inside the record -->",
      "    <description>Some longer description text for record " .. i .. ", to make lines wider.</description>",
      "  </record>",
    })
  end
  table.insert(lines, "</root>")
  vim.fn.writefile(lines, path)
  child.lua("vim.lsp.enable('lemminx', false); vim.cmd.edit(...)", { path })
  --- On the first screen row showing `<record`, whether the tag name and the attribute name after it differ in colour.
  --- Walks cells, not bytes: 'listchars' draws the space between them as a multi-byte `⋅`.
  local function tag_and_attribute_differ()
    local shot = child.get_screenshot()
    local word = { "<", "r", "e", "c", "o", "r", "d" }
    for row = 1, #shot.text do
      local cells = shot.text[row]
      for col = 1, #cells - #word - 2 do
        if vim.deep_equal(vim.list_slice(cells, col, col + #word - 1), word) then
          -- `record` starts one cell after `<`; `id` starts after `<record` and the space cell.
          return shot.attr[row][col + 1] ~= shot.attr[row][col + #word + 1]
        end
      end
    end
    return false
  end
  local highlighted = false
  for _ = 1, 30 do
    child.lua("vim.wait(500, function() return false end, 50); vim.cmd('redraw')")
    highlighted = tag_and_attribute_differ()
    if highlighted then
      break
    end
  end
  vim.fn.delete(path)
  eq(highlighted, true)
end

-- Treesitter's indentexpr walks the whole file on every call: 5.8 s per new line in a 2.4 MB XML file.
T["xml indents with Neovim's own script, correctly and fast"] = function()
  H.start(child)
  child.lua("vim.opt.rtp:append(...)", { vim.env.NVIM_TEST_PARSERS or "" })
  local result = child.lua([=[
    local lines = { "<root>" }
    for i = 1, 5000 do
      vim.list_extend(lines, {
        "  <record id=\"" .. i .. "\">",
        "    <items>",
        "      <item key=\"a\">first</item>",
        "    </items>",
        "  </record>",
      })
    end
    table.insert(lines, "</root>")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.bo.filetype = "xml"
    vim.bo.shiftwidth = 2
    vim.bo.expandtab = true
    local r = { expr = vim.bo.indentexpr }
    -- Line 3 is `    <items>` of record 1: a new line under it goes one level in.
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd([[exe "normal! o<x/>\<Esc>"]])
    r.under_open = vim.fn.indent(4)
    -- Line 6 is now `    </items>`: a new line after it stays at its level.
    vim.api.nvim_win_set_cursor(0, { 6, 0 })
    vim.cmd([[exe "normal! o<y/>\<Esc>"]])
    r.after_close = vim.fn.indent(7)
    vim.cmd("normal! 12000G")
    local s = vim.uv.hrtime()
    vim.cmd([[exe "normal! o<z/>\<Esc>"]])
    r.fast = (vim.uv.hrtime() - s) / 1e6 < 500
    -- Other languages keep Treesitter's indent (C++ has its indent queries; Lua has none, so it uses GetLuaIndent).
    vim.cmd("enew!")
    vim.bo.filetype = "cpp"
    r.cpp_expr = vim.bo.indentexpr == Utils.treesitter.indentexpr
    return r
  ]=])
  eq(result, {
    expr = "XmlIndentGet(v:lnum,0)",
    under_open = 6,
    after_close = 4,
    fast = true,
    cpp_expr = true,
  })
end

-- Neovim 0.13 takes a Lua function for 'indentexpr': it must still indent.
T["treesitter indent through a Lua function option"] = function()
  H.start(child)
  child.lua("vim.opt.rtp:append(...)", { vim.env.NVIM_TEST_PARSERS or "" })
  local result = child.lua([=[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int main() {", "  return 0;", "}" })
    vim.bo.filetype = "cpp"
    vim.bo.shiftwidth = 2
    vim.bo.expandtab = true
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd([[exe "normal! ox;\<Esc>"]])
    return { indentexpr = type(vim.bo.indentexpr), indent = vim.fn.indent(2) }
  ]=])
  eq(result, { indentexpr = "function", indent = 2 })
end

-- Folds come from lua/plugins/treesitter.lua: Treesitter's foldexpr, and indent folds for XML. nvim-origami keeps
-- only its foldtext; its fold provider (LSP, else Treesitter) is off.
T["folds"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      child.lua("vim.opt.rtp:append(...)", { vim.env.NVIM_TEST_PARSERS or "" })
      -- origami loads on VeryLazy; load it now, so a fold provider of its own would already be listening.
      child.lua([[require("lazy").load({ plugins = { "nvim-origami" } })]])
    end,
  },
}

T["folds"]["a language with a folds query: Treesitter's foldexpr, kept after origami loads"] = function()
  local result = child.lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int main() {", "  return 0;", "}" })
    vim.bo.filetype = "cpp"
    local folded = vim.wait(2000, function() return vim.fn.foldlevel(2) > 0 end)
    return {
      method = vim.wo.foldmethod,
      treesitter = vim.wo.foldexpr == vim.treesitter.foldexpr,
      folded = folded,
    }
  ]])
  eq(result, { method = "expr", treesitter = true, folded = true })
end

T["folds"]["XML folds by indent, and keeps XmlIndentGet"] = function()
  local result = child.lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "<a>", "  <b>", "    <c/>", "  </b>", "</a>" })
    vim.bo.filetype = "xml"
    vim.bo.shiftwidth = 2
    return { method = vim.wo.foldmethod, level = vim.fn.foldlevel(3), indentexpr = vim.bo.indentexpr }
  ]])
  eq(result, { method = "indent", level = 2, indentexpr = "XmlIndentGet(v:lnum,0)" })
end

T["folds"]["set for the buffer in its window: another buffer shown there keeps its own"] = function()
  local result = child.lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int main() {", "}" })
    vim.bo.filetype = "cpp"
    vim.cmd("enew")
    return vim.wo.foldmethod
  ]])
  eq(result, "manual")
end

-- nvim-treesitter's SVG <style>/<script> and phpMyAdmin injections are `injection.combined` and match every element,
-- so even a reparse of the visible lines ran them over the whole document: 1.6 s per edit in a 5 MB file.
T["folds"]["XML injects only comments, so a reparse of the visible lines stays cheap in a large file"] = function()
  local result = child.lua([[
    local query = vim.treesitter.query.get("xml", "injections")
    local patterns = vim.tbl_count(query.info.patterns)
    -- About 2 MB of nested elements.
    local lines = { "<catalog>" }
    for i = 1, 20000 do
      vim.list_extend(lines, {
        ('  <item id="%d">'):format(i),
        "    <name>Widget</name>",
        "    <parts><part>a</part><part>b</part></parts>",
        "  </item>",
      })
    end
    table.insert(lines, "</catalog>")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    local parser = vim.treesitter.get_parser(0, "xml")
    parser:parse(true)
    vim.api.nvim_buf_set_lines(0, 40000, 40000, false, { "    <note/>" })
    local start = vim.uv.hrtime()
    parser:parse({ 39975, 40025 })
    return { patterns = patterns, fast = (vim.uv.hrtime() - start) / 1e6 < 200 }
  ]])
  eq(result, { patterns = 1, fast = true })
end

T["textobject moves"] = MiniTest.new_set {
  parametrize = { { "terminal" }, { "vsneo" } },
}

-- Neovim bundles a lua parser, so this needs no install.
T["textobject moves"]["]f is a buffer keymap with a desc in a lua buffer"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  child.lua([[vim.bo.filetype = "lua"]])
  eq(child.lua_get([[vim.fn.maparg("]f", "n", false, true).desc]]), "Next Function Start")
end

T["textobject moves"]["]C and [C stay Neovim's jumps between multicursors"] = function(host)
  H.start(child, { vsneo = host == "vsneo" })
  child.lua([[vim.bo.filetype = "lua"]])
  eq(child.lua_get([[{ vim.fn.maparg("]C", "n"), vim.fn.maparg("[C", "n") }]]), { "", "" })
end

T["git grammars"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      -- A fake parser and a fake fetched folder: .git/HEAD is all the hook reads, so no network or real repo.
      child.lua([[
        _G.fake_url = "https://example.invalid/tree-sitter-fixture"
        _G.fake_rev = "0123456789abcdef0123456789abcdef01234567"
        _G.fake_dir = Utils.treesitter.grammar_dir(_G.fake_url)
        vim.fn.mkdir(_G.fake_dir .. "/.git", "p")
      ]])
    end,
  },
}

--- Adds the fake parser, fires TSUpdate the way nvim-treesitter does before an install, then returns its path.
--- The parser is added before the event, as nvim-treesitter reloads its own table before firing it.
local function fixture_path_after_update(head)
  child.lua("vim.fn.writefile({ ... }, _G.fake_dir .. '/.git/HEAD')", { head })
  return child.lua_get([[(function()
    require("nvim-treesitter.parsers").fixture = { install_info = { url = _G.fake_url, revision = _G.fake_rev } }
    vim.api.nvim_exec_autocmds("User", { pattern = "TSUpdate" })
    return require("nvim-treesitter.parsers").fixture.install_info.path or vim.NIL
  end)()]])
end

T["git grammars"]["uses the fetched folder at the pinned revision"] = function()
  eq(fixture_path_after_update(child.lua_get("_G.fake_rev")), child.lua_get("_G.fake_dir"))
end

T["git grammars"]["keeps the download when the revision differs"] = function()
  eq(fixture_path_after_update("ffffffffffffffffffffffffffffffffffffffff"), vim.NIL)
end

-- An install at startup runs build before any init and before plugin/ files: no hook and no :TSUpdate yet.
T["git grammars"]["build works before init and before :TSUpdate exists"] = function()
  local result = child.lua([[
    vim.api.nvim_del_augroup_by_name("barnt/treesitter_git")
    pcall(vim.api.nvim_del_user_command, "TSUpdate")
    -- The fetch finishes at once, and the update only records its call.
    local calls = {}
    Utils.treesitter.fetch = function() return vim.async.run(function() return {} end) end
    require("nvim-treesitter").update = function(languages, opts)
      table.insert(calls, { languages = languages == nil and "all" or languages, opts = opts })
    end

    require("lazy.core.config").plugins["nvim-treesitter"].build()
    local hooks = vim.api.nvim_get_autocmds({ group = "barnt/treesitter_git", event = "User", pattern = "TSUpdate" })
    return { calls = calls, hooks = #hooks }
  ]])
  eq(result, { calls = { { languages = "all", opts = { summary = true } } }, hooks = 1 })
end

return T
