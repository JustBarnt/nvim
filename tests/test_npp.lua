-- Notepad++ line numbers (lua/utils/npp.lua), checked against Notepad++'s rule applied to the file's bytes: every
-- CRLF, LF and lone CR ends a line. Most cases need only a buffer; the last runs the full config in a child.
local H = dofile("tests/helpers.lua")
local npp = require("utils.npp")

local eq = MiniTest.expect.equality

--- The Notepad++ line of each byte of `bytes` (1-based offsets), as Notepad++ counts them.
---@param bytes string
---@return integer[]
local function reference(bytes)
  local lines, n, i = {}, 1, 1
  while i <= #bytes do
    local b = bytes:sub(i, i)
    lines[i] = n
    if b == "\r" and bytes:sub(i + 1, i + 1) == "\n" then
      lines[i + 1] = n
      n, i = n + 1, i + 2
    else
      if b == "\r" or b == "\n" then
        n = n + 1
      end
      i = i + 1
    end
  end
  return lines
end

--- Writes `bytes` to a .log file, opens it and waits for its index.
---@param bytes string
---@return integer buf, string path
local function open(bytes)
  local path = vim.fn.tempname() .. ".log"
  local f = assert(io.open(path, "wb"))
  f:write(bytes)
  f:close()
  vim.cmd.edit(path)
  local buf = vim.api.nvim_get_current_buf()
  npp.build(buf)
  vim.wait(10000, function()
    return npp.indexes[buf].state ~= "building"
  end, 20)
  return buf, path
end

--- For every byte that is a character in the buffer (line ends aren't), the buffer's Notepad++ line must be the
--- reference's; and every Notepad++ line must start where position() says.
---@param bytes string
local function check(bytes)
  local buf, path = open(bytes)
  local ref = reference(bytes)
  local mismatches = {}
  -- Neovim's lines are the LF-separated pieces of the file, and its columns are bytes (ASCII samples).
  local offset = 1
  for lnum, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    for col = 0, #line - 1 do
      local want = ref[offset + col]
      local got = npp.npp_line(buf, lnum, col)
      if got ~= want then
        table.insert(mismatches, ("line %d col %d: %s, want %s"):format(lnum, col, tostring(got), tostring(want)))
      end
    end
    -- The rest of this Neovim line in the file: its content, the CR of a CRLF that 'fileformat' dos removed, the LF.
    local stop = bytes:find("\n", offset + #line, true)
    offset = (stop or #bytes) + 1
  end
  local last = ref[#bytes] or 1
  for n = 1, last do
    local lnum, col = npp.position(buf, n)
    local line = vim.api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1]
    -- An empty Notepad++ line has no character to check, only its start.
    if col < #line and npp.npp_line(buf, lnum, col) ~= n then
      table.insert(
        mismatches,
        ("position(%d) = %d:%d is on Notepad++ line %s"):format(n, lnum, col, npp.npp_line(buf, lnum, col))
      )
    end
  end
  vim.cmd("bwipeout!")
  vim.fn.delete(path)
  eq(mismatches, {})
end

local T = MiniTest.new_set()

T["CRLF log with lone CRs mid-line, before CRLF, two in a row, and no final line end"] = function()
  check("a1\r\nb2\rmid\r\n\r\r\nc3\r\rx\r\nplain\r\nd4")
end

T["a file with LF-only lines (fileformat unix): a CRLF's CR isn't lone"] = function()
  check("a\r\nb\rc\nd\r\ne\rf\r\ng")
end

T["binary bytes in a line don't stop the scan"] = function()
  check("x\0y\rz\r\nafter\rbinary\r\nend")
end

T["the statusline shows the Notepad++ line only where it differs"] = function()
  local buf, path = open("one\r\ntwo\rthree\r\nfour\r\n")
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  -- `four` is Neovim's line 3 and Notepad++'s line 4.
  eq(npp.status(), "Npp 4")
  vim.cmd("bwipeout!")
  vim.fn.delete(path)
  buf, path = open("one\r\ntwo\r\n")
  eq({ npp.indexes[buf].state, npp.status() }, { "ready", nil })
  vim.cmd("bwipeout!")
  vim.fn.delete(path)
end

T["an edit makes the index stale: nothing shown rather than wrong numbers"] = function()
  local _, path = open("one\r\ntwo\rthree\r\n")
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "new" })
  eq(npp.status(), nil)
  vim.cmd("bwipeout!")
  vim.fn.delete(path)
end

T[":NppLine jumps to the Notepad++ line, in the jumplist"] = function()
  local _, path = open("a\r\nb\rc\r\nd\r\n")
  npp.command("3")
  -- Notepad++ line 3 is `c`: Neovim line 2, after the lone CR.
  eq(vim.api.nvim_win_get_cursor(0), { 2, 2 })
  vim.cmd("normal! \15")
  eq(vim.api.nvim_win_get_cursor(0), { 1, 0 })
  vim.cmd("bwipeout!")
  vim.fn.delete(path)
end

-- With the whole config, plugins bump b:changedtick after a .log is read without changing it; the item must survive
-- that (it once checked the tick and stayed empty).
T["with the full config, opening a .log shows its Notepad++ line in the statusline"] = function()
  local path = vim.fn.tempname() .. ".log"
  local f = assert(io.open(path, "wb"))
  f:write("one\r\ntwo\rthree\r\nfour\r\n")
  f:close()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local shown = child.lua(
    [[
    vim.cmd.edit(...)
    local buf = vim.api.nvim_get_current_buf()
    vim.wait(10000, function() return Utils.npp.indexes[buf] and Utils.npp.indexes[buf].state ~= "building" end, 20)
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    return vim.api.nvim_eval_statusline(vim.o.statusline, {}).str
  ]],
    { path }
  )
  child.stop()
  vim.fn.delete(path)
  eq(shown:find("Npp 4", 1, true) ~= nil, true)
end

T["gL and <leader>j jump in a .log buffer, and exist only there"] = function()
  local path = vim.fn.tempname() .. ".log"
  local f = assert(io.open(path, "wb"))
  f:write("a\r\nb\rc\r\nd\r\n")
  f:close()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local result = child.lua(
    [[
    vim.cmd.edit(...)
    local buf = vim.api.nvim_get_current_buf()
    vim.wait(10000, function() return Utils.npp.indexes[buf] and Utils.npp.indexes[buf].state ~= "building" end, 20)
    local r = {}
    -- Notepad++ line 3 is `c`: Neovim line 2, after the lone CR.
    vim.api.nvim_feedkeys("3gL", "x", false)
    r.gL = vim.api.nvim_win_get_cursor(0)
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.ui.input = function(_, on_confirm) on_confirm("4") end
    vim.fn.maparg("<leader>j", "n", false, true).callback()
    r.leader_j = vim.api.nvim_win_get_cursor(0)
    vim.cmd("enew")
    r.elsewhere = vim.fn.maparg("gL", "n", false, true).buffer == 1
    return r
  ]],
    { path }
  )
  child.stop()
  vim.fn.delete(path)
  -- Notepad++ line 4 is `d`: Neovim line 3.
  eq(result, { gL = { 2, 2 }, leader_j = { 3, 0 }, elsewhere = false })
end

return T
