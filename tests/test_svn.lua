local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

-- A working copy on disk (the file and .svn must exist for realpath and the watcher); svn itself is a stub.
local wc = H.root .. "/.tests/svn/wc"

---@param relative_url string
local function info_xml(relative_url)
  return table.concat({
    '<?xml version="1.0" encoding="UTF-8"?>',
    "<info>",
    '<entry kind="dir" path="." revision="5">',
    "<relative-url>" .. relative_url .. "</relative-url>",
    "<wc-info>",
    "<wcroot-abspath>" .. wc .. "</wcroot-abspath>",
    "</wc-info>",
    "</entry>",
    "</info>",
  }, "\n")
end

-- mini.diff from the tests' mini.nvim, set up with the plugin spec's own opts, and Utils.svn.run replaced by a stub
-- that answers from _G.svn_replies (by subcommand) and records each subcommand in _G.svn_calls.
local function start()
  child.restart { "-u", "NONE" }
  child.lua("vim.opt.rtp:prepend(...)", { H.root .. "/.tests/deps/mini.nvim" })
  child.lua("vim.opt.rtp:prepend(...)", { H.root })
  child.lua(
    [=[
    vim.g.mapleader = " "
    _G.Utils = require("utils")
    _G.svn_calls, _G.svn_replies = {}, {}
    Utils.svn.run = function(args, cwd, on_done)
      table.insert(_G.svn_calls, args[1])
      local reply = _G.svn_replies[args[1]] or { code = 1, stdout = "" }
      vim.schedule(function() on_done(reply) end)
    end
    require("mini.diff").setup(dofile(... .. "/lua/plugins/git/svn.lua").opts())
  ]=],
    { H.root }
  )
end

---@param replies table<string, { code: integer, stdout: string }>
local function edit(replies)
  child.lua("_G.svn_replies = ...", { replies })
  child.cmd("edit " .. vim.fn.fnameescape(wc .. "/a.txt"))
end

---@param subcommand string
---@return integer
local function calls(subcommand)
  return child.lua(
    "local name = ...; return #vim.tbl_filter(function(c) return c == name end, _G.svn_calls)",
    { subcommand }
  )
end

--- Waits until mini.diff has a reference text for the current buffer, and returns it with the summary.
local function wait_ref()
  child.lua([[vim.wait(2000, function()
    local data = MiniDiff.get_buf_data(0)
    return data ~= nil and data.ref_text ~= nil and (vim.b.minidiff_summary or {}).add ~= nil
  end)]])
  return child.lua_get("{ ref = MiniDiff.get_buf_data(0).ref_text, summary = vim.b.minidiff_summary }")
end

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      vim.fn.delete(wc, "rf")
      vim.fn.mkdir(wc .. "/.svn", "p")
      vim.fn.writefile({ "a", "x", "c" }, wc .. "/a.txt")
      start()
    end,
    post_once = child.stop,
  },
}

T["a versioned file is diffed against svn cat"] = function()
  edit { info = { code = 0, stdout = info_xml("^/Project/trunk") }, cat = { code = 0, stdout = "a\nb\nc\n" } }
  local data = wait_ref()
  eq(data.ref, "a\nb\nc\n")
  eq({ data.summary.add, data.summary.change, data.summary.delete }, { 0, 1, 0 })
  eq(child.lua_get("vim.b.svn_branch"), "trunk")
  eq(child.lua_get("vim.b.svn_root"), wc)
end

T["outside a working copy the buffer is not enabled, and svn is not asked again"] = function()
  edit { info = { code = 1, stdout = "" } }
  child.lua("vim.wait(2000, function() return #_G.svn_calls > 0 end)")
  child.lua("vim.wait(100, function() return false end)")
  eq(child.lua_get("MiniDiff.get_buf_data(0)"), vim.NIL)
  -- mini.diff tries to enable on every BufEnter.
  child.cmd("enew | buffer #")
  child.lua("vim.wait(100, function() return false end)")
  eq(calls("info"), 1)
end

T["an unversioned file shows every line as added"] = function()
  edit {
    info = { code = 0, stdout = info_xml("^/Project/trunk") },
    status = { code = 0, stdout = "?       a.txt\n" },
  }
  local data = wait_ref()
  eq(data.ref, "")
  eq(data.summary.add, 3)
end

T["an ignored file has no reference text"] = function()
  edit {
    info = { code = 0, stdout = info_xml("^/Project/trunk") },
    status = { code = 0, stdout = "I       a.txt\n" },
  }
  child.lua("vim.wait(2000, function() return vim.tbl_contains(_G.svn_calls, 'status') end)")
  child.lua("vim.wait(100, function() return false end)")
  eq(child.lua_get("MiniDiff.get_buf_data(0).ref_text"), vim.NIL)
end

T["mini.diff maps nothing globally"] = function()
  for _, lhs in ipairs { "gh", "gH", "[h", "]h", "[H", "]H" } do
    eq(child.lua_get("vim.fn.maparg(..., 'n')", { lhs }), "")
  end
end

T["a change to .svn/wc.db reads BASE again"] = function()
  edit { info = { code = 0, stdout = info_xml("^/Project/trunk") }, cat = { code = 0, stdout = "a\nb\nc\n" } }
  wait_ref()
  eq(calls("cat"), 1)
  vim.fn.writefile({ "x" }, wc .. "/.svn/wc.db")
  child.lua(
    "vim.wait(3000, function() return #vim.tbl_filter(function(c) return c == 'cat' end, _G.svn_calls) > 1 end)"
  )
  eq(calls("cat"), 2)
end

T["keys"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      edit { info = { code = 0, stdout = info_xml("^/Project/trunk") }, cat = { code = 0, stdout = "a\nb\nc\n" } }
      wait_ref()
    end,
  },
}

--- Runs a buffer key's callback in normal mode.
---@param lhs string
local function press(lhs)
  child.lua("vim.fn.maparg(..., 'n', false, true).callback()", { lhs })
end

T["keys"]["are the gitsigns keys, set on the buffer"] = function()
  for _, lhs in ipairs { "]h", "[h", "<leader>hr", "<leader>hR", "<leader>hp", "<leader>hd", "<leader>hq" } do
    eq(child.lua_get("vim.fn.maparg(..., 'n', false, true).buffer", { lhs }), 1)
  end
  eq(child.lua_get("vim.fn.maparg('ih', 'o', false, true).buffer"), 1)
end

T["keys"]["]h goes to the next hunk, [h back"] = function()
  child.lua("vim.api.nvim_win_set_cursor(0, { 1, 0 })")
  press("]h")
  eq(child.lua_get("vim.fn.line('.')"), 2)
  child.lua("vim.api.nvim_win_set_cursor(0, { 3, 0 })")
  press("[h")
  eq(child.lua_get("vim.fn.line('.')"), 2)
end

T["keys"]["<leader>hr resets the hunk under the cursor to BASE"] = function()
  child.lua("vim.api.nvim_win_set_cursor(0, { 2, 0 })")
  press("<leader>hr")
  eq(child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)"), { "a", "b", "c" })
end

T["keys"]["<leader>hd opens BASE on the left in diff mode"] = function()
  press("<leader>hd")
  eq(child.lua_get("#vim.api.nvim_tabpage_list_wins(0)"), 2)
  eq(child.lua_get("vim.wo.diff"), true)
  eq(child.lua_get("vim.fn.expand('%:t')"), "a.txt")
  child.cmd("wincmd h")
  eq(child.lua_get("vim.api.nvim_buf_get_lines(0, 0, -1, false)"), { "a", "b", "c" })
  eq(child.lua_get("vim.wo.diff"), true)
end

T["branch"] = MiniTest.new_set()

local svn = dofile("lua/utils/svn.lua")

T["branch"]["trunk, a branch's name, tags/<name>, in any case"] = function()
  eq(svn.branch("^/Project/trunk"), "trunk")
  eq(svn.branch("^/Project/Trunk/src/lib"), "trunk")
  eq(svn.branch("^/Project/branches/feature-x/src"), "feature-x")
  eq(svn.branch("^/Project/Branches/feature-x"), "feature-x")
  eq(svn.branch("^/Project/tags/v1.2"), "tags/v1.2")
end

T["branch"]["another layout: the URL without ^/"] = function()
  eq(svn.branch("^/other/place"), "other/place")
end

T["parse_info"] = function()
  local xml = "<wcroot-abspath>C:/work/a&amp;b</wcroot-abspath><relative-url>^/My%20Project/trunk</relative-url>"
  eq(svn.parse_info(xml), { root = "C:/work/a&b", url = "^/My Project/trunk" })
  eq(svn.parse_info("<info></info>"), nil)
end

return T
