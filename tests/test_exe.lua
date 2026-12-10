-- lua/utils/exe.lua: executable lookups remembered across sessions. Runs in the test process, with its own cache file
-- and vim.fn.exepath counted, so each case sees when PATH is searched.
local eq = MiniTest.expect.equality

local exe = dofile("lua/utils/exe.lua")
local real_exepath = vim.fn.exepath
local searches ---@type string[]

--- A new session: what was written is read again on the next lookup.
local function new_session()
  vim.wait(1000, function()
    return false
  end, 10)
  exe.reset()
end

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      exe.file = vim.fn.tempname() .. ".json"
      exe.missing_ttl = 24 * 60 * 60
      exe.reset()
      searches = {}
      vim.fn.exepath = function(name)
        table.insert(searches, name)
        return real_exepath(name)
      end
    end,
    post_case = function()
      vim.fn.exepath = real_exepath
    end,
  },
}

T["a found tool: searched once, then remembered across sessions"] = function()
  local first = exe.path("git")
  eq(first ~= nil, true)
  eq(exe.path("git"), first)
  new_session()
  eq(exe.path("git"), first)
  eq(searches, { "git" })
end

T["a missing tool: searched once, remembered across sessions while PATH is the same"] = function()
  eq(exe.has("no-such-tool-zz"), false)
  new_session()
  eq(exe.has("no-such-tool-zz"), false)
  eq(searches, { "no-such-tool-zz" })
end

T["a missing tool is searched again when PATH changes"] = function()
  exe.has("no-such-tool-zz")
  local path = vim.env.PATH
  vim.env.PATH = path .. ";C:\\no-such-folder-zz"
  exe.has("no-such-tool-zz")
  vim.env.PATH = path
  eq(searches, { "no-such-tool-zz", "no-such-tool-zz" })
end

T["a missing tool is searched again once missing_ttl has passed"] = function()
  exe.has("no-such-tool-zz")
  exe.missing_ttl = -1
  exe.has("no-such-tool-zz")
  eq(searches, { "no-such-tool-zz", "no-such-tool-zz" })
end

T["a remembered path that is gone is searched again"] = function()
  local gone = vim.fn.tempname() .. ".exe"
  vim.fn.writefile({ vim.json.encode { mytool = { path = gone, at = os.time(), path_key = "x" } } }, exe.file)
  eq(exe.path("mytool"), nil)
  eq(searches, { "mytool" })
end

return T
