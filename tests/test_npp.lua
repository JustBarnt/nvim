-- How this config uses npp-lines.nvim: its keys and the statusline item. The plugin's own tests are in its repo.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality

local T = MiniTest.new_set()

T["a .log gets gL, <leader>j and the statusline's Notepad++ line"] = function()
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
    local npp = require("npplines")
    vim.wait(10000, function() return npp.indexes[buf] and npp.indexes[buf].state ~= "building" end, 20)
    local r = {}
    -- Notepad++ line 3 is `c`: Neovim line 2, after the lone CR.
    vim.api.nvim_feedkeys("3gL", "x", false)
    r.gL = vim.api.nvim_win_get_cursor(0)
    r.status = vim.api.nvim_eval_statusline(vim.o.statusline, {}).str:find("Npp 3", 1, true) ~= nil
    r.leader_j = vim.fn.maparg("<leader>j", "n", false, true).buffer
    vim.cmd("enew")
    r.elsewhere = vim.fn.maparg("gL", "n", false, true).buffer == 1
    return r
  ]],
    { path }
  )
  child.stop()
  vim.fn.delete(path)
  eq(result, { gL = { 2, 2 }, status = true, leader_j = 1, elsewhere = false })
end

return T
