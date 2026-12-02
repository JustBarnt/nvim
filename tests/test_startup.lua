local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    -- A terminal start bootstraps lazy.nvim into the test data folder. VSNeo starts need it there,
    -- because VSNeo never installs.
    pre_once = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

local function expect_clean_start()
  eq(child.lua_get("vim.v.errmsg"), "")
  eq(child.cmd_capture("messages"), "")
end

T["terminal start has no errors"] = function()
  H.start(child)
  expect_clean_start()
  eq(child.lua_get("vim.g.vsneo"), vim.NIL)
end

-- The repo's lazy-lock.json changes only when you update plugins yourself, never in a test or check run.
T["tests use their own lockfile, not the repo's"] = function()
  H.start(child)
  local lockfile = vim.fs.normalize(child.lua_get([[require("lazy.core.config").options.lockfile]]))
  local test_data = vim.fs.normalize(child.lua_get([[vim.fn.stdpath("data")]]))
  eq(vim.startswith(lockfile, test_data), true)
  eq(lockfile ~= vim.fs.joinpath(H.root, "lazy-lock.json"), true)
end

T["vsneo start has no errors"] = function()
  H.start(child, { vsneo = true })
  expect_clean_start()
end

T["vsneo start loads only vsneo = true plugins"] = function()
  H.start(child, { vsneo = true })
  local not_opted_in = child.lua_get([[
    vim.tbl_map(function(p) return p.name end, vim.tbl_filter(function(p)
      return p._.loaded ~= nil and p.name ~= "lazy.nvim" and p.vsneo ~= true
    end, require("lazy").plugins()))
  ]])
  eq(not_opted_in, {})
end

-- Settles whether defaults.cond also gates dependencies. CLAUDE.md says it does: a VSNeo plugin's
-- dependencies need vsneo = true too. If this fails, that rule is wrong and CLAUDE.md must change.
T["vsneo cond also gates an unmarked dependency"] = function()
  child.restart { "-u", "NONE" }
  child.lua("vim.opt.rtp:prepend(...)", { H.root })
  child.lua("vim.g.vsneo = 1")
  child.lua(
    [[
    local root = ...
    local lazy = require("user.lazy")
    assert(lazy.bootstrap(true), "lazy.nvim missing from the test data folder")
    local opts = lazy.opts(true)
    opts.spec = {
      {
        dir = root .. "/tests/fixtures/fixture-a",
        name = "fixture-a",
        vsneo = true,
        lazy = false,
        dependencies = { { dir = root .. "/tests/fixtures/fixture-b", name = "fixture-b" } },
      },
    }
    require("lazy").setup(opts)
  ]],
    { H.root }
  )
  eq(H.loaded_plugins(child), { "fixture-a" })
end

return T
