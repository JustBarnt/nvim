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

T["loading nvim-dap registers the php adapter and configs"] = function()
  local result = child.lua([[
    local dap = require("dap")
    return {
      command = dap.adapters.php.command,
      script = dap.adapters.php.args[1]:match("mason/packages/php%-debug%-adapter/extension/out/phpDebug%.js$") ~= nil,
      names = vim.tbl_map(function(c) return c.name end, dap.configurations.php),
    }
  ]])
  eq(result, {
    command = "node",
    script = true,
    names = { "Serve and listen", "Listen for Xdebug", "Run this file" },
  })
end

T["php-debug.ini next to the php on PATH is used for debug runs"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({}, vim.fs.joinpath(dir, "php.exe"))
  local result = child.lua(
    [[
    local dir = ...
    vim.env.PATH = dir .. ";" .. vim.env.PATH
    local without = Utils.dap.php_ini_args()
    vim.fn.writefile({}, vim.fs.joinpath(dir, "php-debug.ini"))
    local with = Utils.dap.php_ini_args()
    local run_file = require("dap").configurations.php[3].runtimeArgs()
    return { without = without, with = with, run_file = run_file[2] }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  local ini = vim.fs.joinpath(dir, "php-debug.ini")
  eq(result, { without = {}, with = { "-c", ini }, run_file = ini })
end

T["Serve and listen starts the cake server once"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(vim.fs.joinpath(dir, "Application", "Console"), "p")
  vim.fn.writefile({ "@echo off" }, vim.fs.joinpath(dir, "Application", "Console", "cake.bat"))
  local result = child.lua(
    [[
    local dir = ...
    vim.cmd.cd(dir)
    require("lazy").load { plugins = { "overseer.nvim" } }
    -- The real task would start php -S on port 80: a stand-in with its name stays up like a server instead.
    local real = Utils.overseer.cake_server_task
    Utils.overseer.cake_server_task = function(d, app)
      local def = real(d, app)
      def.cmd = { "ping", "-n", "30", "127.0.0.1" }
      return def
    end
    local ports = { Utils.dap.serve_port(), Utils.dap.serve_port() }
    Utils.overseer.cake_server_task = real
    local overseer = require("overseer")
    local tasks = overseer.list_tasks {
      filter = function(task) return task.name == Utils.overseer.CAKE_SERVER end,
    }
    local count, running = #tasks, tasks[1] and tasks[1].status
    for _, task in ipairs(tasks) do task:dispose(true) end
    return { ports = ports, count = count, running = running == overseer.STATUS.RUNNING }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(result, { ports = { 9003, 9003 }, count = 1, running = true })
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

T["loading nvim-dap sets up nvim-dap-ui and its open and close listeners"] = function()
  local result = child.lua([[
    local dap = require("dap")
    return {
      dapui = package.loaded.dapui ~= nil,
      attach = dap.listeners.before.attach["user.dapui"] == Utils.dap.open_ui,
      launch = dap.listeners.before.launch["user.dapui"] == Utils.dap.open_ui,
      terminated = dap.listeners.before.event_terminated["user.dapui"] == Utils.dap.close_ui,
      exited = dap.listeners.before.event_exited["user.dapui"] == Utils.dap.close_ui,
    }
  ]])
  eq(result, { dapui = true, attach = true, launch = true, terminated = true, exited = true })
end

-- nvim-dap-ui's layout opens without a session, its elements empty.
T["<leader>dl, <leader>dk and <leader>dR open the layout and go to that element"] = function()
  child.lua([[require("dap")]])
  for lhs, filetype in pairs {
    ["<leader>dl"] = "dapui_scopes",
    ["<leader>dk"] = "dapui_stacks",
    ["<leader>dR"] = "dap-repl",
  } do
    child.lua("vim.fn.maparg(..., 'n', false, true).callback()", { lhs })
    child.lua("local ft = ...; vim.wait(1000, function() return vim.bo.filetype == ft end)", { filetype })
    eq({ lhs, child.lua_get("vim.bo.filetype") }, { lhs, filetype })
  end
  -- The layout stayed open: one window per element, not a new layout per key.
  local count = child.lua_get([[#vim.tbl_filter(function(w)
    return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "dapui_scopes"
  end, vim.api.nvim_tabpage_list_wins(0))]])
  eq(count, 1)
end

T["VSNeo loads no debugger plugin"] = function()
  H.start(child, { vsneo = true })
  local loaded = H.loaded_plugins(child)
  for _, name in ipairs { "nvim-dap", "nvim-dap-ui", "nvim-nio", "nvim-dap-virtual-text" } do
    eq({ name, vim.tbl_contains(loaded, name) }, { name, false })
  end
  eq(child.lua_get("package.loaded.dap == nil"), true)
end

return T
