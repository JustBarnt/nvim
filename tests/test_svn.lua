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
-- that answers from _G.svn_replies (by subcommand) after the reply's `delay` in ms, if any, and on the next loop turn,
-- as svn would. It records each subcommand in _G.svn_calls when asked and in _G.svn_answered when it answers.
local function start()
  child.restart { "-u", "NONE" }
  child.lua("vim.opt.rtp:prepend(...)", { H.root .. "/.tests/deps/mini.nvim" })
  child.lua("vim.opt.rtp:prepend(...)", { H.root })
  child.lua(
    [=[
    vim.g.mapleader = " "
    _G.Utils = require("utils")
    _G.svn_calls, _G.svn_answered, _G.svn_replies = {}, {}, {}
    Utils.svn.run = function(args, cwd)
      table.insert(_G.svn_calls, args[1])
      local reply = _G.svn_replies[args[1]] or { code = 1, stdout = "" }
      if reply.delay then
        vim.async.sleep(reply.delay)
      end
      vim.async.await(1, vim.schedule)
      table.insert(_G.svn_answered, args[1])
      return { code = reply.code, stdout = reply.stdout }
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

T["wiping the buffer while svn runs stops that call, with no error"] = function()
  edit {
    info = { code = 0, stdout = info_xml("^/Project/trunk") },
    cat = { code = 0, stdout = "a\nb\nc\n", delay = 300 },
  }
  child.lua("vim.wait(2000, function() return vim.tbl_contains(_G.svn_calls, 'cat') end)")
  child.cmd("bwipeout!")
  child.lua("vim.wait(600, function() return false end)")
  eq(child.lua_get("_G.svn_answered"), { "info" })
  eq(child.cmd_capture("messages"), "")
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

local blame_xml = table.concat({
  '<?xml version="1.0" encoding="UTF-8"?>',
  '<blame><target path="a.txt">',
  '<entry line-number="1"><commit revision="4"><author>bob</author><date>2026-01-01T00:00:00.000000Z</date></commit></entry>',
  '<entry line-number="2"><commit revision="4"><author>bob</author><date>2026-01-01T00:00:00.000000Z</date></commit></entry>',
  '<entry line-number="3"><commit revision="5"><author>ann</author><date>2026-02-01T00:00:00.000000Z</date></commit></entry>',
  "</target></blame>",
}, "\n")

local log_xml = '<log><logentry revision="5"><msg>Fix the &amp; thing\nSecond line</msg></logentry></log>'

T["blame"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      edit {
        info = { code = 0, stdout = info_xml("^/Project/trunk") },
        cat = { code = 0, stdout = "a\nb\nc\n" },
        blame = { code = 0, stdout = blame_xml },
        log = { code = 0, stdout = log_xml },
      }
      wait_ref()
    end,
  },
}

--- The current-line blame text after a CursorHold on `line`, waiting until it stops changing (the log message
--- comes after the blame). nil when nothing shows.
---@param line integer
---@return string?
local function blame_at(line)
  child.lua("vim.api.nvim_win_set_cursor(0, { ..., 0 })", { line })
  child.cmd("doautocmd CursorHold")
  return child.lua([[
    local ns = vim.api.nvim_get_namespaces()["barnt/svn_blame"]
    local function text()
      local marks = vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })
      return marks[1] and vim.trim(marks[1][4].virt_text[1][1]) or nil
    end
    vim.wait(2000, function() local t = text(); return t ~= nil and (t:find(" - ", 1, true) or t:find("Not committed")) end)
    return text()
  ]])
end

T["blame"]["is on by default: author, time and the log summary"] = function()
  local text = blame_at(3)
  eq(text:match("^ann | .- ago %- Fix the & thing$") ~= nil, true)
end

T["blame"]["comes after diagnostics, as gitsigns' does"] = function()
  blame_at(3)
  local priority = child.lua([[
    local ns = vim.api.nvim_get_namespaces()["barnt/svn_blame"]
    return vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })[1][4].priority
  ]])
  -- tiny-inline-diagnostic draws at 2048; gitsigns' blame at 100.
  eq(priority, 100)
end

T["blame"]["a line with a diagnostic has none, and gets it back when the diagnostic goes"] = function()
  child.lua([[
    _G.diag_ns = vim.api.nvim_create_namespace("test")
    vim.diagnostic.set(_G.diag_ns, 0, { { lnum = 2, col = 0, message = "Undefined property", severity = 1 } })
  ]])
  eq(blame_at(3), vim.NIL)
  -- Cleared while the cursor stays: DiagnosticChanged draws it, with no CursorHold.
  local text = child.lua([[
    vim.diagnostic.reset(_G.diag_ns, 0)
    local ns = vim.api.nvim_get_namespaces()["barnt/svn_blame"]
    local function text()
      local marks = vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })
      return marks[1] and vim.trim(marks[1][4].virt_text[1][1]) or nil
    end
    vim.wait(2000, function() return text() ~= nil and text():find(" - ", 1, true) ~= nil end)
    return text()
  ]])
  eq(text:match("^ann | ") ~= nil, true)
  -- And a diagnostic arriving while the blame shows removes it.
  child.lua([[vim.diagnostic.set(_G.diag_ns, 0, { { lnum = 2, col = 0, message = "again", severity = 1 } })]])
  local ns_marks =
    child.lua_get([[#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_get_namespaces()["barnt/svn_blame"], 0, -1, {})]])
  eq(ns_marks, 0)
end

T["blame"]["a changed line is not committed yet"] = function()
  eq(blame_at(2), "Not committed yet")
end

T["blame"]["<leader>ugb turns it off"] = function()
  child.lua("vim.fn.maparg(' ugb', 'n', false, true).callback()")
  eq(blame_at(3), vim.NIL)
end

T["blame"]["blame and log are each asked once"] = function()
  blame_at(3)
  blame_at(1)
  blame_at(3)
  eq({ calls("blame"), calls("log") }, { 1, 2 })
end

T["blame"]["<leader>hb shows the revision and the whole message in a float"] = function()
  child.lua("vim.api.nvim_win_set_cursor(0, { 3, 0 })")
  child.lua("vim.fn.maparg(' hb', 'n', false, true).callback()")
  child.lua([[vim.wait(2000, function()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.api.nvim_win_get_config(win).relative ~= "" then return true end
    end
  end)]])
  local lines = child.lua([[
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.api.nvim_win_get_config(win).relative ~= "" then
        return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
      end
    end
  ]])
  eq(lines[1]:match("^r5  ann  2026%-0") ~= nil, true)
  eq({ lines[3], lines[4] }, { "Fix the & thing", "Second line" })
end

T["base_line"] = MiniTest.new_set()

local base_line = dofile("lua/utils/svn.lua").base_line

T["base_line"]["no hunks: the same line"] = function()
  eq(base_line({}, 4), 4)
end

T["base_line"]["inside an add or change hunk: nil"] = function()
  eq(base_line({ { type = "add", buf_start = 2, buf_count = 2, ref_start = 1, ref_count = 0 } }, 3), nil)
  eq(base_line({ { type = "change", buf_start = 2, buf_count = 1, ref_start = 2, ref_count = 1 } }, 2), nil)
end

T["base_line"]["below hunks: shifted by what they added and removed"] = function()
  -- BASE a b c d; buffer a X Y b d: two lines added after a, c deleted after b.
  local hunks = {
    { type = "add", buf_start = 2, buf_count = 2, ref_start = 1, ref_count = 0 },
    { type = "delete", buf_start = 4, buf_count = 0, ref_start = 3, ref_count = 1 },
  }
  eq(base_line(hunks, 1), 1)
  eq(base_line(hunks, 4), 2)
  eq(base_line(hunks, 5), 4)
end

T["relative_time"] = function()
  local rel = dofile("lua/utils/svn.lua").relative_time
  eq(rel(1000, 1030), "just now")
  eq(rel(0, 3 * 3600), "3 hours ago")
  eq(rel(0, 86400), "1 day ago")
  eq(rel(0, 400 * 86400), "1 year ago")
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
