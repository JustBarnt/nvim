local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
      -- Stand-ins for blink's internal matcher state and for its build task, so no cargo or Rust library is needed.
      child.lua([[
        _G.notes = {}
        vim.notify = function(msg, level) table.insert(_G.notes, { msg = msg, level = level }) end

        _G.fuzzy = { implementation_type = "lua", has_init_db = true }
        function _G.fuzzy.set_implementation(kind) _G.fuzzy.implementation_type = kind end
        package.loaded["blink.cmp.fuzzy"] = _G.fuzzy
        package.loaded["blink.cmp.fuzzy.rust"] = {}

        -- build() returns a task; the test resolves it by hand.
        package.loaded["blink.cmp"].build = function()
          return { on_resolve = function(self, cb) _G.resolve_build = cb return self end }
        end
      ]])
    end,
    post_once = child.stop,
  },
}

local function state()
  return child.lua_get([[{
    type = _G.fuzzy.implementation_type,
    has_init_db = _G.fuzzy.has_init_db,
    notes = vim.tbl_map(function(n) return n.msg:match("^[^:]+: ([^,;:]+)") end, _G.notes),
  }]])
end

T["use_rust switches from Lua and resets the frecency database"] = function()
  eq(child.lua_get("Utils.blink.use_rust()"), true)
  eq(state(), { type = "rust", has_init_db = false, notes = { "switched to the Rust matcher" } })
end

T["use_rust stays on Lua and warns when the Rust library doesn't load"] = function()
  child.lua([[
    package.loaded["blink.cmp.fuzzy.rust"] = nil
    package.preload["blink.cmp.fuzzy.rust"] = function() error("no library for this commit") end
  ]])
  eq(child.lua_get("Utils.blink.use_rust()"), false)
  eq(state(), { type = "lua", has_init_db = true, notes = { "built the Rust matcher but couldn't switch to it" } })
  eq(child.lua_get("_G.notes[1].level"), child.lua_get("vim.log.levels.WARN"))
end

T["use_rust does nothing when already on Rust"] = function()
  child.lua([[_G.fuzzy.implementation_type = "rust"]])
  eq(child.lua_get("Utils.blink.use_rust()"), false)
  eq(state(), { type = "rust", has_init_db = true, notes = {} })
end

T["build returns at once on Lua and switches when the build is done"] = function()
  child.lua("Utils.blink.build()")
  eq(state(), { type = "lua", has_init_db = true, notes = {} })
  child.lua("_G.resolve_build()")
  child.lua("vim.wait(100, function() return _G.fuzzy.implementation_type == 'rust' end)")
  eq(state(), { type = "rust", has_init_db = false, notes = { "switched to the Rust matcher" } })
end

T["build on Rust says a restart is needed and doesn't switch"] = function()
  child.lua([[_G.fuzzy.implementation_type = "rust"]])
  child.lua("Utils.blink.build()")
  eq(state().notes, { "a Rust library is already built" })
  child.lua("_G.resolve_build(); vim.wait(100)")
  eq(state(), { type = "rust", has_init_db = true, notes = { "a Rust library is already built" } })
end

return T
