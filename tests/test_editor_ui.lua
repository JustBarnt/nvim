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
  child.lua([[
    _G.ran = {}
    local cmd = vim.cmd
    vim.cmd = setmetatable({}, {
      __call = function(_, c) table.insert(_G.ran, c) end,
      __index = function(_, k) return cmd[k] end,
    })
    vim.fn.maparg("<S-h>", "n", false, true).callback()
    vim.fn.maparg("<S-l>", "n", false, true).callback()
    vim.cmd = cmd
  ]])
  eq(child.lua_get("_G.ran"), { "BufferLineCyclePrev", "BufferLineCycleNext" })
end

-- A code window with a.txt, and a panel below it: nofile, with 'winfixbuf' as nvim-dap-view sets it, or without as
-- nvim-dap-ui's elements are. b.txt is loaded but not shown. The panel is the current window.
---@param winfixbuf? boolean
local function dap_panel_layout(winfixbuf)
  child.lua("_G.fix = ...", { winfixbuf ~= false })
  child.lua([[
    vim.cmd("edit a.txt | badd b.txt")
    _G.code_win = vim.api.nvim_get_current_win()
    vim.cmd("botright new")
    vim.bo.buftype = "nofile"
    vim.wo.winfixbuf = _G.fix
    _G.panel_win, _G.panel_buf = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  ]])
end

T["from a 'winfixbuf' panel, a bufferline click opens the buffer in the code window"] = function()
  load("bufferline.nvim")
  dap_panel_layout()
  child.lua([[
    require("bufferline.config").options.left_mouse_command(vim.fn.bufnr("b.txt"))
    vim.wait(500, function() return vim.api.nvim_get_current_win() == _G.code_win end)
  ]])
  eq(child.lua_get("vim.api.nvim_get_current_win() == _G.code_win"), true)
  eq(child.lua_get("vim.fn.expand('%:t')"), "b.txt")
  eq(child.lua_get("vim.api.nvim_win_get_buf(_G.panel_win) == _G.panel_buf"), true)
end

T["from a 'winfixbuf' panel, <S-l> cycles in the code window"] = function()
  load("bufferline.nvim")
  dap_panel_layout()
  child.lua([[vim.fn.maparg("<S-l>", "n", false, true).callback()]])
  eq(child.lua_get("vim.api.nvim_get_current_win() == _G.code_win"), true)
  eq(child.lua_get("vim.fn.expand('%:t')"), "b.txt")
  eq(child.lua_get("vim.api.nvim_win_get_buf(_G.panel_win) == _G.panel_buf"), true)
end

T["from a nvim-dap-ui panel (nofile, no 'winfixbuf'), <S-l> leaves the panel alone"] = function()
  load("bufferline.nvim")
  dap_panel_layout(false)
  child.lua([[vim.fn.maparg("<S-l>", "n", false, true).callback()]])
  eq(child.lua_get("vim.api.nvim_get_current_win() == _G.code_win"), true)
  eq(child.lua_get("vim.fn.expand('%:t')"), "b.txt")
  eq(child.lua_get("vim.api.nvim_win_get_buf(_G.panel_win) == _G.panel_buf"), true)
end

T["with no window that can switch, a notice and no error"] = function()
  child.lua([[
    vim.wo.winfixbuf = true
    _G.notes = {}
    vim.notify = function(msg) table.insert(_G.notes, msg) end
    Utils.ui.in_main_window(function() error("ran") end)
  ]])
  eq(child.lua_get("_G.notes"), { "No window here can show another buffer" })
end

T["help opens where edgy puts it, no wincmd L"] = function()
  eq(child.lua_get([[pcall(vim.api.nvim_get_autocmds, { group = "barnt/help_split" })]]), false)
end

return T
