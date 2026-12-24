-- How this config uses throughline.nvim: the spec, the key, and the hosts. The plugin's behavior is tested in its repo.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set { hooks = { post_once = child.stop } }

T["the terminal loads the plugin and <leader>uf toggles it"] = function()
  H.start(child)
  eq(vim.tbl_contains(H.loaded_plugins(child), "throughline.nvim"), true)
  eq(child.fn.exists(":Throughline"), 2)
  local map = child.lua_get([[vim.fn.maparg("<leader>uf", "n", false, true)]])
  eq({ map.rhs, map.desc }, { "<Plug>(ThroughlineToggle)", "Toggle: Focus Mode" })
  eq(child.fn.maparg("<Plug>(ThroughlineToggle)", "n") ~= "", true)
end

T["VSNeo has neither the plugin nor the key"] = function()
  H.start(child, { vsneo = true })
  eq(vim.tbl_contains(H.loaded_plugins(child), "throughline.nvim"), false)
  eq(child.fn.maparg("<leader>uf", "n"), "")
  eq(child.fn.exists(":Throughline"), 0)
end

return T
