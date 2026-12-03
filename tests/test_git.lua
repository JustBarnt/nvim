local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      -- A gitsigns stand-in that records calls, then the real key setup on the current buffer.
      child.lua([[
        _G.calls = {}
        package.loaded.gitsigns = setmetatable({}, { __index = function(_, name)
          return function(...) table.insert(_G.calls, { name, ... }) end
        end })
        Utils.git.gitsigns_on_attach(vim.api.nvim_get_current_buf())
      ]])
    end,
    post_once = child.stop,
  },
}

---@param lhs string
local function press(lhs)
  child.lua("_G.calls = {}; vim.fn.maparg(..., 'n', false, true).callback()", { lhs })
  return child.lua_get("_G.calls")
end

-- main had these reversed.
T["]h goes to the next hunk, [h to the previous"] = function()
  eq(press("]h"), { { "nav_hunk", "next" } })
  eq(press("[h"), { { "nav_hunk", "prev" } })
end

T["<leader>hd diffs this, <leader>hD against the last commit"] = function()
  eq(press("<leader>hd"), { { "diffthis" } })
  eq(press("<leader>hD"), { { "diffthis", "~" } })
end

T["in diff mode ]h is Vim's own change motion"] = function()
  child.lua([[
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a", "b", "c", "d" })
    vim.cmd("vnew")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a", "x", "c", "y" })
    vim.cmd("windo diffthis")
    Utils.git.gitsigns_on_attach(vim.api.nvim_get_current_buf())
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
  ]])
  eq(press("]h"), {})
  eq(child.lua_get("vim.api.nvim_win_get_cursor(0)[1]"), 2)
end

return T
