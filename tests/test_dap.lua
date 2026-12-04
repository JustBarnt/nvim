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

T["the arrows are not mapped after startup"] = function()
  eq(arrow_maps(), none)
end

-- easy-dotnet registers its adapter at startup, which loads nvim-dap with it (5e-3, option A).
T["easy-dotnet registers its adapter and C# config with nvim-dap"] = function()
  local result = child.lua([[
    require("lazy").load { plugins = { "easy-dotnet.nvim" } }
    local dap = require("dap")
    return {
      adapter = type(dap.adapters["easy-dotnet"]),
      cs = vim.tbl_map(function(c) return c.name end, dap.configurations.cs or {}),
      mem_cpu_usage = require("easy-dotnet.options").get_option("debugger").mem_cpu_usage,
    }
  ]])
  eq(result, { adapter = "function", cs = { "easy-dotnet" }, mem_cpu_usage = false })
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

T["loading nvim-dap registers codelldb and both C/C++ configs"] = function()
  local result = child.lua([[
    local dap = require("dap")
    local names = function(ft)
      return vim.tbl_map(function(c) return c.name end, dap.configurations[ft])
    end
    return {
      adapter = dap.adapters.codelldb.executable.command:match("mason/packages/codelldb/extension/adapter/codelldb%.exe$") ~= nil,
      c = names("c"),
      cpp = names("cpp"),
    }
  ]])
  eq(result, { adapter = true, c = { "CMake target", "Executable path" }, cpp = { "CMake target", "Executable path" } })
end

T["CMake targets come from each preset's file api reply, labelled by preset"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({
    vim.json.encode {
      version = 3,
      configurePresets = {
        { name = "ninja-debug", binaryDir = "${sourceDir}/build/${presetName}" },
        { name = "vs", binaryDir = "${sourceDir}/build/${presetName}" },
        -- Never configured: adds nothing.
        { name = "unconfigured", binaryDir = "${sourceDir}/build/${presetName}" },
      },
    },
  }, dir .. "/CMakePresets.json")
  H.cmake_reply(dir .. "/build/ninja-debug", { { name = "Debug", exe = "app.exe" } })
  H.cmake_reply(dir .. "/build/vs", { { name = "Debug", exe = "Debug/app.exe" }, { name = "Release", exe = "x.exe" } })
  local result = child.lua(
    [[
    local targets, root = Utils.dap.cmake_targets(...)
    return { root = root, labels = vim.tbl_map(Utils.dap.target_label, targets), path = targets[2].path }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(
    result,
    { root = dir, labels = { "app (ninja-debug)", "app (vs, Debug)" }, path = dir .. "/build/vs/Debug/app.exe" }
  )
end

T["the CMake target config aborts with a notification when nothing is configured"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(
    { vim.json.encode { version = 3, configurePresets = { { name = "x" } } } },
    dir .. "/CMakePresets.json"
  )
  local result = child.lua(
    [[
    vim.cmd.cd(...)
    local notes = {}
    vim.notify = function(msg) table.insert(notes, msg) end
    -- Stands in for nvim-dap's run coroutine: records what the config's program resumes it with.
    local got
    local run_co = coroutine.create(function() got = coroutine.yield() end)
    coroutine.resume(run_co)
    coroutine.resume(Utils.dap.cmake_program(), run_co)
    vim.wait(1000, function() return got ~= nil end)
    return { aborted = got == require("dap").ABORT, notes = notes }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(result.aborted, true)
  eq(#result.notes, 1)
  eq(result.notes[1]:find("<leader>or", 1, true) ~= nil, true)
end

T["VSNeo loads no debugger plugin"] = function()
  H.start(child, { vsneo = true })
  local loaded = H.loaded_plugins(child)
  eq(vim.tbl_contains(loaded, "nvim-dap"), false)
  eq(vim.tbl_contains(loaded, "nvim-dap-view"), false)
  eq(child.lua_get("package.loaded.dap == nil"), true)
end

return T
