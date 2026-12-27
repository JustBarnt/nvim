-- How this config uses svn-signs.nvim: the mini.diff spec and the keys. The plugin's own tests are in its repo. There
-- is no svn at home and the spec is disabled without it, so the spec's init and opts are run here by hand.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality

local T = MiniTest.new_set()

T["SvnSignsAttach gets the gitsigns keys, and mini.diff maps nothing globally"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local result = child.lua([[
    local spec = dofile("lua/plugins/git/svn.lua")
    spec.init()
    vim.opt.rtp:prepend("D:/Personal/Github/svn-signs.nvim")
    vim.cmd("runtime plugin/svnsigns.lua")
    vim.opt.rtp:prepend(".tests/deps/mini.nvim")
    require("mini.diff").setup(spec.opts())
    local global = vim.fn.maparg("gh", "n")
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_exec_autocmds("User", { pattern = "SvnSignsAttach", data = { buf = buf } })
    local keys = {}
    for _, key in ipairs { "]h", "[h", "<leader>hr", "<leader>hR", "<leader>hp", "<leader>hd", "<leader>hq",
      "<leader>hQ", "<leader>hb", "<leader>ugb" } do
      local map = vim.fn.maparg(key, "n", false, true)
      -- A <Plug> map the plugin does not define would leave the key doing nothing.
      if map.buffer ~= 1 or vim.fn.maparg(map.rhs, "n") == "" then
        table.insert(keys, key)
      end
    end
    local ih = vim.fn.maparg("ih", "o", false, true)
    return { global = global, broken = keys, ih = ih.buffer == 1 and vim.fn.maparg(ih.rhs, "o") ~= "" }
  ]])
  child.stop()
  eq(result, { global = "", broken = {}, ih = true })
end

T["the changes key and the conflict view's keys run maps the plugin defines"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local broken = child.lua([[
    local spec = dofile("lua/plugins/git/svn.lua")
    spec.init()
    vim.opt.rtp:prepend("D:/Personal/Github/svn-signs.nvim")
    vim.cmd("runtime plugin/svnsigns.lua")
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_exec_autocmds("User", { pattern = "SvnSignsConflict", data = { buf = buf } })
    local broken = {}
    for _, key in ipairs { "]x", "[x", "<leader>co", "<leader>ct", "<leader>cb", "<leader>ca", "<leader>cx" } do
      local map = vim.fn.maparg(key, "n", false, true)
      if map.buffer ~= 1 or vim.fn.maparg(map.rhs, "n") == "" then
        table.insert(broken, key)
      end
    end
    if vim.fn.maparg(spec.keys[1][2], "n") == "" then
      table.insert(broken, spec.keys[1][1])
    end
    return broken
  ]])
  child.stop()
  eq(broken, {})
end

return T
