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
    local opts = lazy.opts("vsneo")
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

T["obsidian start has no errors"] = function()
  H.start(child, { obsidian = true })
  expect_clean_start()
end

T["obsidian start loads only obsidian = true plugins"] = function()
  H.start(child, { obsidian = true })
  local not_opted_in = child.lua_get([[
    vim.tbl_map(function(p) return p.name end, vim.tbl_filter(function(p)
      return p._.loaded ~= nil and p.name ~= "lazy.nvim" and p.obsidian ~= true
    end, require("lazy").plugins()))
  ]])
  eq(not_opted_in, {})
end

-- The host shares the terminal's data folder: installing from it would write there from inside Obsidian.
T["a host never installs or checks for updates"] = function()
  H.start(child)
  local opts = child.lua_get([[
    (function()
      local lazy = require("user.lazy")
      local pick = function(o) return { o.install.missing, o.checker.enabled, o.change_detection.enabled } end
      return { terminal = pick(lazy.opts()), vsneo = pick(lazy.opts("vsneo")), obsidian = pick(lazy.opts("obsidian")) }
    end)()
  ]])
  eq(opts, { terminal = { true, true, true }, vsneo = { false, false, false }, obsidian = { false, false, false } })
end

T["obsidian keys run the Obsidian command and drop <leader>rw"] = function()
  H.start(child, { obsidian = true })
  child.lua([[vim.fn.maparg(" ff", "n", false, true).callback()]])
  child.lua([[vim.fn.maparg(" at", "n", false, true).callback()]])
  child.lua([[vim.fn.maparg("H", "n", false, true).callback()]])
  child.lua([[vim.fn.maparg("L", "n", false, true).callback()]])
  eq(child.lua_get("_G.ob_calls"), {
    "switcher:open",
    "quickadd:choice:cap-task",
    "workspace:previous-tab",
    "workspace:next-tab",
  })
  eq(child.lua_get([[vim.fn.maparg(" rw", "n")]]), "")
  -- user/keymaps.lua still loads in the host: j is its gj/gk map.
  eq(child.lua_get([[vim.fn.maparg("j", "n")]]), "v:count == 0 ? 'gj' : 'j'")
end

T["obsidian host does not hard wrap typed text at the plugin's textwidth"] = function()
  H.start(child, { obsidian = true })
  child.lua([[
    local file = vim.fn.tempname() .. ".md"
    vim.fn.writefile({ "- first item" }, file)
    vim.cmd.edit(vim.fn.fnameescape(file))
    -- The plugin sets this in the buffer it opens.
    vim.bo.textwidth = 80
  ]])
  child.type_keys("A", (" word"):rep(40), "<Esc>")
  eq(child.lua_get("vim.api.nvim_buf_line_count(0)"), 1)
  eq(child.lua_get([[vim.bo.formatoptions:find("[tc]") == nil]]), true)
end

T["obsidian-host.lua starts the normal config as the host"] = function()
  child.restart { "-u", H.root .. "/obsidian-host.lua" }
  eq(child.lua_get("vim.g.obsidian"), true)
  eq(child.lua_get([[package.loaded["user.keymaps_obsidian"] ~= nil]]), true)
  expect_clean_start()
end

return T
