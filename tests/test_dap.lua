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

local arrows = { "<Down>", "<Right>", "<Left>", "<Up>" }

---@return string[] descriptions of the arrow mappings, "" where an arrow has none
local function arrow_maps()
  return child.lua_get(
    [[vim.tbl_map(function(lhs)
      return vim.fn.maparg(lhs, "n", false, true).desc or ""
    end, ...)]],
    { arrows }
  )
end

local stepping = { "Step Over", "Step Into", "Step Out", "Restart Frame" }
local none = { "", "", "", "" }

-- main required nvim-dap at startup through Utils.dap.init().
T["nvim-dap is not loaded and the arrows are not mapped after startup"] = function()
  eq(child.lua_get("package.loaded.dap == nil"), true)
  eq(arrow_maps(), none)
end

T["a session maps the arrows to stepping, the last one ending removes them"] = function()
  child.lua("Utils.dap.on_session(nil, { id = 1 })")
  eq(arrow_maps(), stepping)
  child.lua("Utils.dap.on_session({ id = 1 }, nil)")
  eq(arrow_maps(), none)
end

T["the arrows stay while another session still runs"] = function()
  child.lua("Utils.dap.on_session(nil, { id = 1 })")
  child.lua("Utils.dap.on_session(nil, { id = 2 })")
  -- The second session ends: focus moves to the first, so `new` is not nil.
  child.lua("Utils.dap.on_session({ id = 2 }, { id = 1 })")
  eq(arrow_maps(), stepping)
  child.lua("Utils.dap.on_session({ id = 1 }, nil)")
  eq(arrow_maps(), none)
end

T["<leader>db is mapped, and loading nvim-dap registers the listener and signs"] = function()
  eq(child.lua_get([[vim.fn.maparg("<leader>db", "n", false, true).desc]]), "Toggle Breakpoint")
  child.lua([[require("dap")]])
  eq(child.lua_get([[require("dap").listeners.on_session["user.dap"] == Utils.dap.on_session]]), true)
  eq(child.lua_get([[vim.fn.sign_getdefined("DapBreakpoint")[1].text == Utils.ui.icons.dap.Breakpoint]]), true)
end

T["VSNeo loads no debugger plugin"] = function()
  H.start(child, { vsneo = true })
  local loaded = H.loaded_plugins(child)
  eq(vim.tbl_contains(loaded, "nvim-dap"), false)
  eq(vim.tbl_contains(loaded, "nvim-dap-view"), false)
  eq(child.lua_get("package.loaded.dap == nil"), true)
end

return T
