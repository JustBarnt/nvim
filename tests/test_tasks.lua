local H = dofile("tests/helpers.lua")
local cmake = dofile("lua/utils/cmake.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local root ---@type string

---@param files table<string, table>
local function presets(files)
  for name, data in pairs(files) do
    vim.fn.writefile({ vim.json.encode(data) }, vim.fs.joinpath(root, name))
  end
end

local T = MiniTest.new_set()

T["cmake presets"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      root = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(root, "p")
    end,
    post_case = function()
      vim.fn.delete(root, "rf")
    end,
  },
}

T["cmake presets"]["build and configure presets, hidden ones left out"] = function()
  presets {
    ["CMakePresets.json"] = {
      version = 3,
      configurePresets = { { name = "base", hidden = true }, { name = "x64-release", inherits = "base" } },
      buildPresets = { { name = "build-release", configurePreset = "x64-release" } },
    },
  }
  eq(cmake.names(root, "buildPresets"), { "build-release" })
  eq(cmake.names(root, "configurePresets"), { "x64-release" })
end

T["cmake presets"]["user presets first, and win a shared name"] = function()
  presets {
    ["CMakePresets.json"] = { version = 3, buildPresets = { { name = "shared", jobs = 1 }, { name = "project" } } },
    ["CMakeUserPresets.json"] = { version = 3, buildPresets = { { name = "mine" }, { name = "shared", jobs = 8 } } },
  }
  eq(cmake.names(root, "buildPresets"), { "mine", "shared", "project" })
  eq(cmake.presets(root, "buildPresets").shared.jobs, 8)
end

T["cmake presets"]["root is found from a subfolder"] = function()
  presets { ["CMakePresets.json"] = { version = 3 } }
  vim.fn.mkdir(vim.fs.joinpath(root, "src/deep"), "p")
  eq(vim.fs.normalize(cmake.root(vim.fs.joinpath(root, "src/deep"))), root)
end

-- The shape of Waku's CMakePresets.json: MSVC marked by architecture strategy "external".
local waku = {
  version = 6,
  configurePresets = {
    { name = "base", hidden = true, generator = "Ninja", binaryDir = "${sourceDir}/build/${presetName}" },
    {
      name = "arm64-release",
      inherits = "base",
      architecture = { value = "arm64", strategy = "external" },
    },
    { name = "x64-release", inherits = "base", architecture = { value = "x64", strategy = "external" } },
    { name = "mingw", inherits = "base" },
    {
      name = "cl-base",
      hidden = true,
      cacheVariables = { CMAKE_CXX_COMPILER = { type = "FILEPATH", value = "cl.exe" } },
    },
    { name = "cl-debug", inherits = { "base", "cl-base" } },
  },
  buildPresets = {
    { name = "arm64-release", configurePreset = "arm64-release" },
    { name = "x64-release", configurePreset = "x64-release" },
  },
}

T["cmake presets"]["msvc arch from Waku's presets"] = function()
  presets { ["CMakePresets.json"] = waku }
  eq(cmake.msvc_arch(root, "x64-release"), "x64")
  eq(cmake.msvc_arch(root, "arm64-release"), "arm64")
  eq(cmake.msvc_arch(root, "mingw"), nil)
  eq(cmake.msvc_arch(root, "cl-debug"), "x64")
  eq(cmake.msvc_arch(root, "missing"), nil)
end

T["cmake presets"]["build preset leads to its configure preset"] = function()
  presets { ["CMakePresets.json"] = waku }
  eq(cmake.build_configure_preset(root, "arm64-release"), "arm64-release")
  eq(cmake.build_configure_preset(root, "missing"), nil)
end

T["cmake presets"]["build folder follows inherits and expands the preset name"] = function()
  presets { ["CMakePresets.json"] = waku }
  eq(cmake.binary_dir(root, "x64-release"), root .. "/build/x64-release")
  eq(cmake.binary_dir(root, "cl-debug"), root .. "/build/cl-debug")
  eq(cmake.binary_dir(root, "missing"), nil)
end

T["cmake presets"]["file api query is written once"] = function()
  local build = root .. "/build/x64"
  cmake.query_codemodel(build)
  cmake.query_codemodel(build)
  eq(vim.fn.filereadable(build .. "/.cmake/api/v1/query/client-nvim/codemodel-v2"), 1)
end

T["cmake presets"]["file api: no reply yet"] = function()
  eq(cmake.executables(root .. "/build/x64"), nil)
end

T["cmake presets"]["file api: a single-config build's executable"] = function()
  local build = root .. "/build/ninja"
  H.cmake_reply(build, { { name = "Debug", exe = "app.exe" } })
  eq(cmake.executables(build), {
    { name = "app", path = build .. "/app.exe", config = "Debug", multi_config = false },
  })
end

T["cmake presets"]["file api: a multi-config build lists Debug and RelWithDebInfo"] = function()
  local build = root .. "/build/vs"
  H.cmake_reply(build, {
    { name = "Debug", exe = "Debug/app.exe" },
    { name = "Release", exe = "Release/app.exe" },
    { name = "MinSizeRel", exe = "MinSizeRel/app.exe" },
    { name = "RelWithDebInfo", exe = "RelWithDebInfo/app.exe" },
  })
  eq(cmake.executables(build), {
    { name = "app", path = build .. "/Debug/app.exe", config = "Debug", multi_config = true },
    { name = "app", path = build .. "/RelWithDebInfo/app.exe", config = "RelWithDebInfo", multi_config = true },
  })
end

T["cmake presets"]["inherits cycle ends"] = function()
  presets {
    ["CMakePresets.json"] = {
      version = 3,
      configurePresets = { { name = "a", inherits = "b" }, { name = "b", inherits = "a" } },
    },
  }
  eq(cmake.msvc_arch(root, "a"), nil)
end

T["msvc"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

T["msvc"]["vcvarsall argument is host_target"] = function()
  local msvc = dofile("lua/utils/msvc.lua")
  eq(msvc.arg("arm64", "x64"), "x64_arm64")
  eq(msvc.arg("x64", "x64"), "x64")
  eq(msvc.arg("X64", "x64"), "x64")
end

T["msvc"]["call line pins the toolset and fails loudly"] = function()
  local msvc = dofile("lua/utils/msvc.lua")
  local install = vim.fs.normalize(vim.fn.tempname())
  local build = vim.fs.joinpath(install, "VC/Auxiliary/Build")
  vim.fn.mkdir(build, "p")
  vim.fn.writefile({}, vim.fs.joinpath(build, "vcvarsall.bat"))
  local vcvars = vim.fs.joinpath(build, "vcvarsall.bat"):gsub("/", "\\")
  eq(
    msvc.call_line("x64_arm64", { install = install, toolset = "14.44" }),
    ('call "%s" x64_arm64 -vcvars_ver=14.44 >nul || exit /b 1'):format(vcvars)
  )
  eq(msvc.call_line("x64", { install = install }), ('call "%s" x64 >nul || exit /b 1'):format(vcvars))
  vim.fn.delete(install, "rf")
  -- An install that is gone has no vcvarsall.bat.
  eq(msvc.call_line("x64", { install = install }), nil)
end

-- These run vcvarsall.bat, so they need Visual Studio with two toolsets (Brent's machines have 14.44 and 14.51).
T["msvc"]["real vcvarsall: pinned toolset, and clangd's fallback"] = function()
  local msvc = dofile("lua/utils/msvc.lua")
  local vcvars = msvc.vcvarsall()
  if not vcvars then
    MiniTest.skip("no Visual Studio with the C++ tools")
  end
  local install = vim.fs.normalize(vcvars):match("^(.-)/VC/Auxiliary/Build/vcvarsall%.bat$")
  local toolsets = vim.fn.readdir(vim.fs.joinpath(install, "VC/Tools/MSVC"))
  if #toolsets < 2 then
    MiniTest.skip("only one MSVC toolset installed")
  end
  table.sort(toolsets)
  local oldest = toolsets[1]
  eq(msvc.env("x64", { install = install, toolset = oldest }).VCToolsVersion, oldest)

  -- clangd: a toolset that is not installed falls back to the install's newest, with a warning.
  local result = child.lua(
    [[
    local install, missing = ...
    local warnings = {}
    vim.notify_once = function(msg) table.insert(warnings, msg) end
    local env = require("utils.clangd").vcvars_env("x64", { install = install, toolset = missing })
    return { version = env and env.VCToolsVersion, warnings = warnings }
  ]],
    { install, "14.99" }
  )
  eq(result.version, toolsets[#toolsets])
  eq(#result.warnings, 1)
  eq(result.warnings[1]:find("14.99", 1, true) ~= nil, true)
end

T["overseer"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

T["overseer"]["the cmake generator and Git Checkout are registered"] = function()
  child.lua([[require("lazy").load { plugins = { "overseer.nvim" } }]])
  local names = child.lua_get([[(function()
    local names = {}
    for _, t in ipairs(require("utils.overseer").templates) do table.insert(names, t.name) end
    return names
  end)()]])
  eq(names, { "cmake", "git checkout", "msbuild", "cake" })
  eq(child.lua_get("vim.v.errmsg"), "")
end

-- A Visual Studio C++ solution: its Debug|x86 builds the project's Debug|Win32.
local app_sln = {
  "Global",
  "\tGlobalSection(SolutionConfigurationPlatforms) = preSolution",
  "\t\tDebug|x86 = Debug|x86",
  "\t\tDebug|x64 = Debug|x64",
  "\tEndGlobalSection",
  "\tGlobalSection(ProjectConfigurationPlatforms) = postSolution",
  "\t\t{6B1E2F0A-3C4D-4E5F-8A9B-0C1D2E3F4A5B}.Debug|x86.ActiveCfg = Debug|Win32",
  "\t\t{6B1E2F0A-3C4D-4E5F-8A9B-0C1D2E3F4A5B}.Debug|x86.Build.0 = Debug|Win32",
  "\t\t{6B1E2F0A-3C4D-4E5F-8A9B-0C1D2E3F4A5B}.Debug|x64.ActiveCfg = Debug|x64",
  "\t\t{6B1E2F0A-3C4D-4E5F-8A9B-0C1D2E3F4A5B}.Debug|x64.Build.0 = Debug|x64",
  "\tEndGlobalSection",
  "EndGlobal",
}

--- msbuild_tasks for `dir`/src in the child, after remembering `remembered` (nil: nothing picked) for App.sln.
---@param dir string
---@param remembered string?
local function msbuild_tasks(dir, remembered)
  return child.lua(
    [[
    local dir, remembered = ...
    local vcxproj = require("utils.vcxproj")
    -- No Visual Studio needed: a stand-in MSBuild path, and the configuration :VcxprojDatabase remembered.
    vcxproj.msbuild = function() return "C:/VS/MSBuild.exe" end
    vcxproj.store_file = dir .. "/configs.json"
    if remembered ~= vim.NIL then
      vcxproj.remember(dir .. "/App.sln", remembered)
    end
    local tasks = require("utils.overseer").msbuild_tasks(dir .. "/src")
    -- Only cmd and cwd: the components table mixes list and keys, which can't cross to this process.
    local first = tasks[1].builder()
    return {
      names = vim.tbl_map(function(t) return t.name end, tasks),
      first = { cmd = first.cmd, cwd = first.cwd },
      none = require("utils.overseer").msbuild_tasks(vim.fn.tempname()),
    }
  ]],
    { dir, remembered or vim.NIL }
  )
end

T["overseer"]["msbuild: build, rebuild and clean of the active configuration only, mapped to the solution's"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/src", "p")
  vim.fn.writefile(app_sln, dir .. "/App.sln")
  -- :VcxprojDatabase remembers the project's Debug|Win32; the solution builds it as Debug|x86.
  local result = msbuild_tasks(dir, "Debug|Win32")
  vim.fn.delete(dir, "rf")
  eq(result.names, {
    "msbuild build App.sln (Debug|x86)",
    "msbuild rebuild App.sln (Debug|x86)",
    "msbuild clean App.sln (Debug|x86)",
  })
  eq(result.first.cmd, {
    "C:/VS/MSBuild.exe",
    dir .. "/App.sln",
    "-nologo",
    "-m",
    "-v:minimal",
    "-t:Build",
    "-p:Configuration=Debug",
    "-p:Platform=x86",
    "-p:GenerateFullPaths=true",
  })
  eq(result.first.cwd, dir)
  eq(result.none, "No .slnx, .sln or .vcxproj")
end

T["overseer"]["msbuild: every configuration until one is picked, or when the solution builds none like it"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/src", "p")
  vim.fn.writefile(app_sln, dir .. "/App.sln")
  local every = {
    "msbuild build App.sln (Debug|x86)",
    "msbuild rebuild App.sln (Debug|x86)",
    "msbuild clean App.sln (Debug|x86)",
    "msbuild build App.sln (Debug|x64)",
    "msbuild rebuild App.sln (Debug|x64)",
    "msbuild clean App.sln (Debug|x64)",
  }
  eq(msbuild_tasks(dir).names, every)
  eq(msbuild_tasks(dir, "Release|Win32").names, every)
  vim.fn.delete(dir, "rf")
end

T["overseer"]["msbuild: a library inside a bigger solution builds the bigger one, as the statusline shows"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/LibUtils/src", "p")
  vim.fn.mkdir(dir .. "/db", "p")
  vim.fn.writefile(app_sln, dir .. "/ConTCP.sln")
  vim.fn.writefile(app_sln, dir .. "/LibUtils/LibUtils.sln")
  vim.fn.writefile({ "int f() { return 0; }" }, dir .. "/LibUtils/src/util.cpp")
  vim.fn.writefile({
    vim.json.encode {
      { directory = dir .. "/LibUtils/src", file = "util.cpp", command = "cl.exe /c util.cpp" },
    },
  }, dir .. "/db/compile_commands.json")
  vim.fn.writefile({ vim.json.encode { solution = dir .. "/ConTCP.sln" } }, dir .. "/db/vcxproj.json")
  local names = child.lua(
    [[
    local dir = ...
    local vcxproj, clangd = require("utils.vcxproj"), require("utils.clangd")
    vcxproj.msbuild = function() return "C:/VS/MSBuild.exe" end
    vcxproj.store_file = dir .. "/configs.json"
    clangd.store_file = dir .. "/clangd-databases.json"
    vcxproj.remember(dir .. "/ConTCP.sln", "Debug|Win32")
    clangd.save(dir, dir .. "/db")
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/LibUtils/src/util.cpp"))
    local tasks = require("utils.overseer").msbuild_tasks(dir .. "/LibUtils/src")
    return vim.tbl_map(function(t) return t.name end, tasks)
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(names, {
    "msbuild build ConTCP.sln (Debug|x86)",
    "msbuild rebuild ConTCP.sln (Debug|x86)",
    "msbuild clean ConTCP.sln (Debug|x86)",
  })
end

T["overseer"]["the cake server is offered when <app>\\Console\\cake.bat exists, as php -S with xdebug on"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(vim.fs.joinpath(dir, "Application", "Console"), "p")
  vim.fn.mkdir(vim.fs.joinpath(dir, "Vendor"), "p")
  vim.fn.writefile({ "@echo off" }, vim.fs.joinpath(dir, "Application", "Console", "cake.bat"))
  local result = child.lua(
    [[
    local dir = ...
    local o = require("utils.overseer")
    -- As at work, where php-debug.ini (php.ini without ionCube) sits next to php.exe.
    Utils.dap.php_ini_args = function() return { "-c", "C:/PHP/php-debug.ini" } end
    local tasks = o.cake_tasks(dir)
    local def = tasks[1].builder()
    return {
      names = vim.tbl_map(function(t) return t.name end, tasks),
      cmd = def.cmd,
      cwd = def.cwd,
      none = o.cake_tasks(vim.fs.joinpath(dir, "Vendor")),
    }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  local webroot = dir .. "/Application/webroot"
  eq(result, {
    names = { "cake server (debug)" },
    -- The command `cake server` runs (ServerShell::main), with the debugger on for this one process.
    cmd = {
      "php",
      "-c",
      "C:/PHP/php-debug.ini",
      "-d",
      "xdebug.mode=debug",
      "-d",
      "xdebug.start_with_request=yes",
      "-d",
      "xdebug.client_host=127.0.0.1",
      "-d",
      "xdebug.client_port=9003",
      "-S",
      "127.0.0.1:80",
      "-t",
      webroot,
      webroot .. "/index.php",
    },
    cwd = dir,
    none = "No <app>\\Console\\cake.bat",
  })
end

T["overseer"]["one ready-to-run entry per preset, found from a subfolder"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(vim.fs.joinpath(dir, "src"), "p")
  vim.fn.writefile({ vim.json.encode(waku) }, vim.fs.joinpath(dir, "CMakePresets.json"))
  local result = child.lua(
    [[
    local dir = ...
    local tasks = require("utils.overseer").cmake_tasks(dir .. "/src")
    local by_name, names = {}, {}
    for _, t in ipairs(tasks) do
      by_name[t.name] = t
      table.insert(names, t.name)
    end
    return {
      names = names,
      params = vim.tbl_map(function(t) return t.params == nil end, tasks),
      fresh = by_name["cmake configure --fresh (mingw)"].builder().cmd,
      plain = by_name["cmake configure (mingw)"].builder().cmd,
      build = by_name["cmake build (arm64-release)"].builder().cmd[1],
      none = require("utils.overseer").cmake_tasks(vim.fn.tempname()),
    }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(result.names, {
    "cmake configure (arm64-release)",
    "cmake configure --fresh (arm64-release)",
    "cmake configure (x64-release)",
    "cmake configure --fresh (x64-release)",
    "cmake configure (mingw)",
    "cmake configure --fresh (mingw)",
    "cmake configure (cl-debug)",
    "cmake configure --fresh (cl-debug)",
    "cmake build (arm64-release)",
    "cmake build (x64-release)",
  })
  -- No params: overseer runs them without its form.
  eq(vim.tbl_contains(result.params, false), false)
  eq(result.plain, { "cmake", "--preset", "mingw" })
  eq(result.fresh, { "cmake", "--preset", "mingw", "--fresh" })
  -- A build preset is wrapped through its configure preset's MSVC marker.
  eq(result.build, "cmd.exe")
  eq(type(result.none), "string")
end

T["overseer"]["configure writes the file api query; one target builds in its preset's folder"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ vim.json.encode(waku) }, vim.fs.joinpath(dir, "CMakePresets.json"))
  local result = child.lua(
    [[
    local dir = ...
    local o = require("utils.overseer")
    local by_name = {}
    for _, t in ipairs(o.cmake_tasks(dir)) do by_name[t.name] = t end
    by_name["cmake configure (mingw)"].builder()
    local single = { name = "app", path = "", config = "Debug", multi_config = false }
    local multi = { name = "app", path = "", config = "RelWithDebInfo", multi_config = true }
    return {
      query = vim.fn.filereadable(dir .. "/build/mingw/.cmake/api/v1/query/client-nvim/codemodel-v2"),
      single = o.build_target_task(dir, "mingw", single).cmd,
      multi = o.build_target_task(dir, "mingw", multi).cmd,
      names = { o.build_target_task(dir, "mingw", single).name, o.build_target_task(dir, "mingw", multi).name },
      msvc = o.build_target_task(dir, "x64-release", single).cmd[1],
    }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(result.query, 1)
  eq(result.single, { "cmake", "--build", dir .. "/build/mingw", "--target", "app" })
  eq(result.multi, { "cmake", "--build", dir .. "/build/mingw", "--target", "app", "--config", "RelWithDebInfo" })
  eq(result.msvc, "cmd.exe")
  eq(result.names, { "cmake build app (mingw)", "cmake build app (mingw, RelWithDebInfo)" })
end

T["overseer"]["one checkout entry per local branch, worktree branches left out"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  local function git(...)
    local r = vim.system({ "git", "-c", "user.name=test", "-c", "user.email=test@test", ... }, { cwd = dir }):wait()
    assert(r.code == 0, r.stderr)
  end
  git("init", "-q", "-b", "main")
  git("commit", "-q", "--allow-empty", "-m", "first")
  git("branch", "feature/a")
  git("branch", "fix-b")
  -- Checked out in another worktree, like main in ~/.config/nvim: git won't check it out twice.
  git("worktree", "add", "-q", dir .. "-wt", "-b", "elsewhere")
  local result = child.lua(
    [[
    local dir = ...
    local o = require("utils.overseer")
    local tasks = o.checkout_tasks(dir)
    return {
      names = vim.tbl_map(function(t) return t.name end, tasks),
      params = vim.tbl_map(function(t) return t.params == nil end, tasks),
      defn = tasks[1].builder(),
      outside = o.checkout_tasks(vim.fn.tempname()),
    }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  vim.fn.delete(dir .. "-wt", "rf")
  eq(result.names, { "git checkout feature/a", "git checkout fix-b" })
  eq(vim.tbl_contains(result.params, false), false)
  eq(result.defn.cmd, { "git", "checkout", "feature/a" })
  eq(vim.fs.normalize(result.defn.cwd), dir)
  eq(result.outside, "Not a git repository")
end

T["overseer"]["quickfix cursor stays at the bottom when the task finishes"] = function()
  local script = vim.fs.normalize(vim.fn.tempname()) .. ".lua"
  vim.fn.writefile({ 'for i = 1, 60 do print("line " .. i) end' }, script)
  local lines = child.lua(
    [[
    require("lazy").load { plugins = { "overseer.nvim" } }
    local overseer = require("overseer")
    local script = ...
    local function run(components)
      vim.fn.setqflist({}, "f")
      local task = overseer.new_task {
        cmd = { vim.v.progpath, "--clean", "--headless", "-l", script },
        components = components,
      }
      task:start()
      vim.wait(10000, function() return task:is_complete() end, 20)
      local winid = vim.fn.getqflist({ winid = 0 }).winid
      local line = vim.api.nvim_win_get_cursor(winid)[1]
      local last = vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(winid))
      vim.cmd("cclose")
      return { line = line, last = last }
    end
    return {
      without = run { { "on_output_quickfix", open = true }, "default" },
      with = run { { "on_output_quickfix", open = true }, "user.qf_keep_cursor", "default" },
    }
  ]],
    { script }
  )
  vim.fn.delete(script)
  -- Without the component the replace on completion moves the window to the first entry: the bug.
  eq(lines.without.line, 1)
  eq(lines.with.line, lines.with.last)
  eq(lines.with.last >= 60, true)
end

T["overseer"]["MSVC presets run inside vcvarsall.bat, others plainly"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ vim.json.encode(waku) }, vim.fs.joinpath(dir, "CMakePresets.json"))
  local result = child.lua(
    [[
    local root = ...
    local o = require("utils.overseer")
    local wrapped = o.cmake_cmd(root, "x64-release", { "cmake", "--preset", "x64-release" })
    local plain = o.cmake_cmd(root, "mingw", { "cmake", "--preset", "mingw" })
    local script = wrapped[#wrapped]
    return { wrapped = wrapped, plain = plain, lines = vim.fn.readfile(script) }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(result.plain, { "cmake", "--preset", "mingw" })
  eq({ result.wrapped[1], result.wrapped[2], result.wrapped[3] }, { "cmd.exe", "/d", "/c" })
  eq(result.lines[1], "@echo off")
  MiniTest.expect.equality(result.lines[2]:match('^call ".-vcvarsall%.bat" x64 >nul || exit /b 1$') ~= nil, true)
  eq(result.lines[3], "cmake --preset x64-release")
  eq(result.lines[4], "exit /b %errorlevel%")
end

T["overseer"]["keys exist, neonuget is gone"] = function()
  eq(child.lua_get([[vim.fn.maparg("<leader>or", "n", false, true).desc]]), "Run Overseer Task")
  eq(child.lua_get([[vim.fn.maparg("<leader>oo", "n", false, true).desc]]), "Overseer Task List")
  eq(child.lua_get([[require("lazy.core.config").spec.plugins["neonuget"] == nil]]), true)
end

return T
