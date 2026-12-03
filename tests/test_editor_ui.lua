local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

---@param name string lazy.nvim plugin name
local function load(name)
  child.lua("require('lazy').load { plugins = { ... } }", { name })
end

T["gra opens tiny-code-action"] = function()
  child.lua([[
    _G.calls = 0
    package.loaded["tiny-code-action"] = { code_action = function() _G.calls = _G.calls + 1 end }
    Utils.lsp.set_keymaps(0, "lua_ls")
    vim.fn.maparg("gra", "n", false, true).callback()
  ]])
  eq(child.lua_get("_G.calls"), 1)
end

-- main's time-machine moved the global undodir for every file.
T["time-machine leaves undodir at Neovim's default"] = function()
  load("time-machine.nvim")
  eq(child.lua_get("vim.o.undodir"), child.lua_get([[vim.api.nvim_get_option_info2("undodir", {}).default]]))
end

-- Otherwise each message shows twice: inline, and as a virtual line.
T["tiny-inline-diagnostic turns off virtual lines and text"] = function()
  load("tiny-inline-diagnostic.nvim")
  -- Only these fields: the whole config holds functions (jump.on_jump), which cannot cross to the test process.
  eq(child.lua_get("{ vim.diagnostic.config().virtual_lines, vim.diagnostic.config().virtual_text }"), { false, false })
end

T["<S-h> and <S-l> follow bufferline's order"] = function()
  load("bufferline.nvim")
  eq(child.lua_get([[vim.fn.maparg("<S-h>", "n")]]):lower(), "<cmd>bufferlinecycleprev<cr>")
  eq(child.lua_get([[vim.fn.maparg("<S-l>", "n")]]):lower(), "<cmd>bufferlinecyclenext<cr>")
end

T["help opens where edgy puts it, no wincmd L"] = function()
  eq(child.lua_get([[pcall(vim.api.nvim_get_autocmds, { group = "barnt/help_split" })]]), false)
end

return T
