local H = {}

H.root = vim.fs.normalize(vim.fn.getcwd())

--- Restarts the child and sources init.lua after startup, the way VSNeo sources it.
--- mini.test always starts children with --clean, so the repo goes on the runtimepath by hand.
---
--- Every vim.keymap.set call is logged in `_G.keymap_log` ({ lhs, desc, source }), so tests can check descriptions.
--- With `vsneo = true`, `_G.vsneo` is a stub that logs each call in `_G.vsneo_calls` as { name, args... }, and the
--- :Sethandler and :Vsc commands exist as no-ops. Both only exist inside VSNeo.
--- With `obsidian = true`, `vim.g.obsidian` is set as obsidian-host.lua sets it, and `:Ob` (which only exists inside
--- Obsidian's Vim Motions plugin) logs each call's argument in `_G.ob_calls`.
---@param child MiniTest.child
---@param opts? { vsneo?: boolean, obsidian?: boolean }
function H.start(child, opts)
  opts = opts or {}
  child.restart { "-u", "NONE" }
  child.lua("vim.opt.rtp:prepend(...)", { H.root })
  child.lua([[
    _G.keymap_log = {}
    local set = vim.keymap.set
    vim.keymap.set = function(mode, lhs, rhs, opts)
      local source = debug.getinfo(2, "S").source
      table.insert(_G.keymap_log, { lhs = lhs, desc = opts and opts.desc, source = source })
      return set(mode, lhs, rhs, opts)
    end
  ]])
  if opts.vsneo then
    child.lua([[
      vim.g.vsneo = 1
      _G.vsneo_calls = {}
      _G.vsneo = setmetatable({}, {
        __index = function(_, name)
          return function(...)
            table.insert(_G.vsneo_calls, { name, ... })
          end
        end,
      })
      vim.api.nvim_create_user_command("Sethandler", function() end, { nargs = "*" })
      vim.api.nvim_create_user_command("Vsc", function() end, { nargs = "*" })
    ]])
  end
  if opts.obsidian then
    child.lua([[
      vim.g.obsidian = true
      _G.ob_calls = {}
      vim.api.nvim_create_user_command("Ob", function(o)
        table.insert(_G.ob_calls, o.args)
      end, { nargs = "*" })
    ]])
  end
  child.lua("dofile(...)", { H.root .. "/init.lua" })
end

--- Names of loaded plugins, without lazy.nvim itself.
---@param child MiniTest.child
---@return string[]
function H.loaded_plugins(child)
  return child.lua_get([[
    vim.tbl_map(function(p) return p.name end, vim.tbl_filter(function(p)
      return p._.loaded ~= nil and p.name ~= "lazy.nvim"
    end, require("lazy").plugins()))
  ]])
end

--- Runs the callback of a Lua keymap and returns what the vsneo stub recorded.
---@param child MiniTest.child
---@param mode string
---@param lhs string
---@return table[]
function H.vsneo_calls_for(child, mode, lhs)
  return child.lua_get(
    [[(function(mode, lhs)
      _G.vsneo_calls = {}
      vim.fn.maparg(lhs, mode, false, true).callback()
      return _G.vsneo_calls
    end)(...)]],
    { mode, lhs }
  )
end

--- Writes a CMake file API codemodel reply into `build`, laid out as CMake 4.3 wrote it for a Ninja and a Visual
--- Studio build: an index file, a codemodel listing each configuration's targets, a file per target. Each
--- configuration has an `app` executable (its .exe and .pdb) and the ALL_BUILD utility target. An older index that
--- points at nothing is written too: the index whose name sorts last must win.
---@param build string
---@param configs { name: string, exe: string }[]
function H.cmake_reply(build, configs)
  local dir = vim.fs.joinpath(build, ".cmake", "api", "v1", "reply")
  vim.fn.mkdir(dir, "p")
  local function write(name, data)
    vim.fn.writefile({ vim.json.encode(data) }, vim.fs.joinpath(dir, name))
  end
  local configurations = {}
  for i, config in ipairs(configs) do
    local app, all = "target-app-" .. i .. ".json", "target-all-" .. i .. ".json"
    local pdb = (config.exe:gsub("%.exe$", ".pdb"))
    write(app, { name = "app", type = "EXECUTABLE", artifacts = { { path = config.exe }, { path = pdb } } })
    write(all, { name = "ALL_BUILD", type = "UTILITY" })
    table.insert(configurations, {
      name = config.name,
      targets = { { name = "ALL_BUILD", jsonFile = all }, { name = "app", jsonFile = app } },
    })
  end
  write("codemodel-v2-1.json", { configurations = configurations })
  write("index-2026-01-01T00-00-00-0000.json", { reply = {} })
  write("index-2026-12-03T00-00-00-0000.json", {
    reply = { ["client-nvim"] = { ["codemodel-v2"] = { jsonFile = "codemodel-v2-1.json" } } },
  })
end

return H
