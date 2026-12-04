-- User commands (lua/user/commands.lua), in a child Neovim with the terminal config.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      child.lua([[
        _G.notes = {}
        vim.notify = function(msg, level) table.insert(_G.notes, { msg = msg, level = level }) end
      ]])
    end,
    post_once = child.stop,
  },
}

---@param lines string[]
local function set(lines)
  child.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  -- Close the undo block, so the test's change gets its own (see test_format.lua).
  child.lua("vim.bo.undolevels = vim.bo.undolevels")
end

local function lines()
  return child.api.nvim_buf_get_lines(0, 0, -1, false)
end

T["IncMatches"] = MiniTest.new_set()

T["IncMatches"]["keeps the first matching line, numbers the later ones per line"] = function()
  set { "id = 1", "other", "id = 2", "id, id" }
  child.cmd("IncMatches id")
  eq(lines(), { "id = 1", "other", "id2 = 2", "id3, id3" })
end

T["IncMatches"]["takes a Vim regex"] = function()
  set { "userId", "orderId", "plain", "fooId bar" }
  child.cmd([[IncMatches \<\w\+Id\>]])
  eq(lines(), { "userId", "orderId2", "plain", "fooId3 bar" })
end

T["IncMatches"]["works on a range"] = function()
  set { "x", "x", "x", "x" }
  child.cmd("2,3IncMatches x")
  eq(lines(), { "x", "x", "x2", "x" })
end

T["IncMatches"]["is one undo step"] = function()
  set { "a", "a", "a" }
  child.cmd("IncMatches a")
  eq(lines(), { "a", "a2", "a3" })
  child.type_keys("u")
  eq(lines(), { "a", "a", "a" })
end

T["IncMatches"]["warns when nothing matches, and changes nothing"] = function()
  set { "a", "b" }
  child.cmd("IncMatches zzz")
  eq(lines(), { "a", "b" })
  eq(child.lua_get("_G.notes[1].level"), child.lua_get("vim.log.levels.WARN"))
end

T["IncMatches"]["reports an invalid pattern, and changes nothing"] = function()
  set { "a(", "a(" }
  child.cmd([[IncMatches a\(]])
  eq(lines(), { "a(", "a(" })
  eq(child.lua_get("_G.notes[1].level"), child.lua_get("vim.log.levels.ERROR"))
end

return T
