-- lua/utils/clangd.lua only reads files (except vcvars_env), so these run in the test process itself on small
-- projects written to a temporary folder. No compiler or clangd is needed.
local clangd = dofile("lua/utils/clangd.lua")

local eq = MiniTest.expect.equality

local root ---@type string

--- Writes files under the test root. Values are file contents; tables are written as JSON.
---@param files table<string, string|table>
local function project(files)
  for path, content in pairs(files) do
    local full = vim.fs.joinpath(root, path)
    vim.fn.mkdir(vim.fs.dirname(full), "p")
    vim.fn.writefile(vim.split(type(content) == "table" and vim.json.encode(content) or content, "\n"), full)
  end
end

---@param path string
---@param seconds integer
local function set_mtime(path, seconds)
  vim.uv.fs_utime(vim.fs.joinpath(root, path), seconds, seconds)
end

local function at(path)
  return vim.fs.joinpath(root, path)
end

local notes ---@type string[]
local real_notify = vim.notify

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      root = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(root, "p")
      -- Saved choices go to a temporary file, never the real state folder.
      clangd.store_file = vim.fs.joinpath(root, ".store/clangd-databases.json")
      clangd.check_times_file = vim.fs.joinpath(root, ".store/clangd-check-times.json")
      notes = {}
      vim.notify = function(msg)
        table.insert(notes, msg)
      end
    end,
    post_case = function()
      vim.notify = real_notify
      vim.fn.delete(root, "rf")
    end,
  },
}

local msvc_entry =
  { { directory = "C:/w", file = "a.cpp", command = '"C:/VS/VC/Tools/MSVC/14.4/bin/Hostx64/x64/cl.exe" /c a.cpp' } }
local gxx_entry =
  { { directory = "C:/w", file = "a.cpp", arguments = { "C:/msys64/ucrt64/bin/g++.exe", "-c", "a.cpp" } } }

--- A .sln with one project, as Visual Studio writes it. A .vcxproj makes it a C++ solution, a .csproj a C# one.
---@param project string the project's path relative to the solution
---@return string
local function sln(project)
  local name = vim.fn.fnamemodify(project, ":t:r")
  return table.concat({
    "Microsoft Visual Studio Solution File, Format Version 12.00",
    ('Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "%s", "%s", "{6B1E2F0A-3C4D-4E5F-8A9B-0C1D2E3F4A5B}"'):format(
      name,
      project
    ),
    "EndProject",
    "Global",
    "EndGlobal",
  }, "\n")
end
local cpp_sln, cs_sln = sln("app\\app.vcxproj"), sln("Api\\Api.csproj")

T["find_database"] = MiniTest.new_set()

T["find_database"]["at the root"] = function()
  project { ["compile_commands.json"] = msvc_entry }
  eq(clangd.find_database(root), root)
end

T["find_database"]["in build/"] = function()
  project { ["build/compile_commands.json"] = msvc_entry }
  eq(clangd.find_database(root), at("build"))
end

-- Waku's layout: build/<preset>/, which clangd does not search.
T["find_database"]["preset binaryDir through inherits"] = function()
  project {
    ["CMakePresets.json"] = {
      version = 3,
      configurePresets = {
        { name = "base", hidden = true, binaryDir = "${sourceDir}/build/${presetName}" },
        { name = "release", inherits = "base" },
      },
    },
    ["build/release/compile_commands.json"] = gxx_entry,
  }
  eq(clangd.find_database(root), at("build/release"))
end

T["find_database"]["newest of several presets"] = function()
  project {
    ["CMakePresets.json"] = {
      version = 3,
      configurePresets = {
        { name = "debug", binaryDir = "${sourceDir}/build/${presetName}" },
        { name = "release", binaryDir = "${sourceDir}/build/${presetName}" },
      },
    },
    ["build/debug/compile_commands.json"] = gxx_entry,
    ["build/release/compile_commands.json"] = gxx_entry,
  }
  set_mtime("build/debug/compile_commands.json", 2000000000)
  set_mtime("build/release/compile_commands.json", 1000000000)
  eq(clangd.find_database(root), at("build/debug"))
end

T["find_database"]["user presets win over project presets"] = function()
  project {
    ["CMakePresets.json"] = { version = 3, configurePresets = { { name = "dev", binaryDir = "${sourceDir}/build/a" } } },
    ["CMakeUserPresets.json"] = {
      version = 3,
      configurePresets = { { name = "dev", binaryDir = "${sourceDir}/build/b" } },
    },
    ["build/a/compile_commands.json"] = gxx_entry,
    ["build/b/compile_commands.json"] = gxx_entry,
  }
  eq(clangd.find_database(root), at("build/b"))
end

T["find_database"]["search without presets"] = function()
  project { ["out/build/x64-debug/compile_commands.json"] = gxx_entry }
  eq(clangd.find_database(root), at("out/build/x64-debug"))
end

T["find_database"]["nothing found"] = function()
  project { ["src/a.cpp"] = "int main() {}" }
  eq(clangd.find_database(root), nil)
end

T["detect_toolchain"] = MiniTest.new_set()

T["detect_toolchain"]["quoted cl.exe in command"] = function()
  project { ["compile_commands.json"] = msvc_entry }
  eq(clangd.detect_toolchain(root), { kind = "msvc", compiler = "C:/VS/VC/Tools/MSVC/14.4/bin/Hostx64/x64/cl.exe" })
end

T["detect_toolchain"]["g++ in arguments"] = function()
  project { ["compile_commands.json"] = gxx_entry }
  eq(clangd.detect_toolchain(root), { kind = "gnu", compiler = "C:/msys64/ucrt64/bin/g++.exe" })
end

T["detect_toolchain"]["clang-cl from CMakeCache.txt when the database is empty"] = function()
  project {
    ["compile_commands.json"] = "[]",
    ["CMakeCache.txt"] = "CMAKE_BUILD_TYPE:STRING=Debug\nCMAKE_CXX_COMPILER:FILEPATH=C:/LLVM/bin/clang-cl.exe",
  }
  eq(clangd.detect_toolchain(root), { kind = "msvc", compiler = "C:/LLVM/bin/clang-cl.exe" })
end

T["vcvars_arch"] = function()
  eq(clangd.vcvars_arch("C:/VS/VC/Tools/MSVC/14.4/bin/Hostx64/x64/cl.exe"), "x64")
  eq(clangd.vcvars_arch("C:/VS/VC/Tools/MSVC/14.4/bin/HostX64/x86/cl.exe"), "x64_x86")
  eq(clangd.vcvars_arch("C:/LLVM/bin/clang-cl.exe"), "x64")
end

T["msvc_toolchain"] = function()
  eq(
    clangd.msvc_toolchain(
      "C:/Program Files/Microsoft Visual Studio/18/Community/VC/Tools/MSVC/14.51.36231/bin/Hostx64/x64/cl.exe"
    ),
    { install = "C:/Program Files/Microsoft Visual Studio/18/Community", toolset = "14.51.36231" }
  )
  -- VS 2022, lower case as some generators write it.
  eq(
    clangd.msvc_toolchain(
      "c:/program files/microsoft visual studio/2022/professional/vc/tools/msvc/14.44.35207/bin/hostx64/x86/cl.exe"
    ),
    { install = "c:/program files/microsoft visual studio/2022/professional", toolset = "14.44.35207" }
  )
  -- Visual Studio's clang-cl: its install, no toolset (vcvarsall picks the newest).
  eq(clangd.msvc_toolchain("C:/VS/18/Community/VC/Tools/Llvm/x64/bin/clang-cl.exe"), { install = "C:/VS/18/Community" })
  -- A standalone LLVM: neither, so the newest Visual Studio is used.
  eq(clangd.msvc_toolchain("C:/LLVM/bin/clang-cl.exe"), {})
end

-- main's parser used ^(%w+)= and dropped these names.
T["parse_set keeps names with _ and ("] = function()
  local env =
    clangd.parse_set("ProgramFiles(x86)=C:\\Program Files (x86)\r\nVSCMD_ARG_TGT_ARCH=x64\r\nINCLUDE=C:\\a;C:\\b\r\n")
  eq(env["ProgramFiles(x86)"], "C:\\Program Files (x86)")
  eq(env.VSCMD_ARG_TGT_ARCH, "x64")
  eq(env.INCLUDE, "C:\\a;C:\\b")
end

-- Only these reach clangd; PATH and the rest of vcvars' environment do not.
T["toolchain_env keeps the toolchain variables, any case, and drops PATH"] = function()
  local env = clangd.toolchain_env {
    INCLUDE = "C:\\inc",
    Lib = "C:\\lib",
    VCToolsInstallDir = "C:\\VC\\Tools\\MSVC\\14.4\\",
    PATH = "C:\\Windows",
    PROMPT_MULTILINE_INDICATOR = "\27[2m",
  }
  eq(env.INCLUDE, "C:\\inc")
  eq(env.LIB, "C:\\lib")
  eq(env.VCToolsInstallDir, "C:\\VC\\Tools\\MSVC\\14.4\\")
  eq(env.PATH, nil)
  eq(env.PROMPT_MULTILINE_INDICATOR, nil)
end

-- Waku: VS 2022's clangd 19 crashed on VS 2026's MSVC headers; VS 2026 ships its own, newer clangd.
T["msvc_clangd"] = MiniTest.new_set()

local cl = "VS/18/Professional/VC/Tools/MSVC/14.52.37025/bin/Hostx64/x64/cl.exe"

T["msvc_clangd"]["the same install's Llvm/x64/bin first"] = function()
  project {
    [cl] = "",
    ["VS/18/Professional/VC/Tools/Llvm/x64/bin/clangd.exe"] = "",
    ["VS/18/Professional/VC/Tools/Llvm/bin/clangd.exe"] = "",
  }
  eq(clangd.msvc_clangd(at(cl)), at("VS/18/Professional/VC/Tools/Llvm/x64/bin/clangd.exe"))
end

T["msvc_clangd"]["then Llvm/bin"] = function()
  project { [cl] = "", ["VS/18/Professional/VC/Tools/Llvm/bin/clangd.exe"] = "" }
  eq(clangd.msvc_clangd(at(cl)), at("VS/18/Professional/VC/Tools/Llvm/bin/clangd.exe"))
end

T["msvc_clangd"]["none in that install: nil, so PATH's clangd is used"] = function()
  project { [cl] = "" }
  eq(clangd.msvc_clangd(at(cl)), nil)
end

T["msvc_clangd"]["clang-cl: the clangd beside it"] = function()
  project { ["LLVM/bin/clang-cl.exe"] = "", ["LLVM/bin/clangd.exe"] = "" }
  eq(clangd.msvc_clangd(at("LLVM/bin/clang-cl.exe")), at("LLVM/bin/clangd.exe"))
end

T["command"] = MiniTest.new_set()

T["command"]["gnu: database folder and query-driver"] = function()
  project { ["build/release/compile_commands.json"] = gxx_entry }
  local cmd, env = clangd.command(root, { "no-such-clangd" })
  eq(cmd, {
    "no-such-clangd",
    "--compile-commands-dir=" .. at("build/release"),
    "--query-driver=C:/msys64/ucrt64/bin/g++.exe",
  })
  eq(env, nil)
end

T["command"]["a .clangd CompilationDatabase setting wins"] = function()
  project {
    [".clangd"] = "CompileFlags:\n  CompilationDatabase: build/release",
    ["build/release/compile_commands.json"] = gxx_entry,
  }
  local cmd = clangd.command(root, { "no-such-clangd" })
  eq(cmd, { "no-such-clangd", "--query-driver=C:/msys64/ucrt64/bin/g++.exe" })
end

T["command"]["nothing found: plain clangd and one notification"] = function()
  local cmd, env = clangd.command(root, { "no-such-clangd" })
  eq(cmd, { "no-such-clangd" })
  eq(env, nil)
  clangd.command(root, { "no-such-clangd" })
  eq(#notes, 1)
  eq(notes[1]:find(":ClangdDatabase", 1, true) ~= nil, true)
  eq(notes[1]:find(":VcxprojDatabase", 1, true), nil)
end

T["command"]["nothing found by a Visual Studio solution: the notification offers :VcxprojDatabase"] = function()
  project { ["app.sln"] = cpp_sln, ["src/main.cpp"] = "int main() {}" }
  clangd.command(at("src"), { "no-such-clangd" })
  eq(#notes, 1)
  eq(notes[1]:find(":ClangdDatabase", 1, true) ~= nil, true)
  eq(notes[1]:find(":VcxprojDatabase (or <leader>cV) to write one from app.sln", 1, true) ~= nil, true)
end

local saved_cwd
T["check_dir"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      saved_cwd = vim.fn.getcwd()
    end,
    post_case = function()
      vim.fn.chdir(saved_cwd)
    end,
  },
}

T["check_dir"]["a solution's folder without a database: the notice, without opening a file"] = function()
  project { ["app.sln"] = cpp_sln }
  clangd.check_dir(root)
  eq(#notes, 1)
  eq(notes[1]:find("write one from app.sln", 1, true) ~= nil, true)
  -- clangd starting later for the same root says nothing more.
  clangd.command(root, { "no-such-clangd" })
  eq(#notes, 1)
end

T["check_dir"]["a solution in a repository's subfolder, Neovim started there: the repository's root, the solution named"] = function()
  project { [".git/HEAD"] = "ref: refs/heads/main", ["build/msw/wx.sln"] = cpp_sln, ["src/a.cpp"] = "" }
  vim.fn.chdir(at("build/msw"))
  clangd.check_dir(vim.fn.getcwd())
  eq(#notes, 1)
  eq(notes[1]:find("for " .. root .. ".", 1, true) ~= nil, true)
  eq(notes[1]:find("write one from wx.sln", 1, true) ~= nil, true)
end

T["check_dir"]["a CMake project without a database: the notice without :VcxprojDatabase"] = function()
  project { [".git/HEAD"] = "ref: refs/heads/main", ["CMakeLists.txt"] = "project(a)" }
  clangd.check_dir(root)
  eq(#notes, 1)
  eq(notes[1]:find(":VcxprojDatabase", 1, true), nil)
end

T["check_dir"]["silent for a repository that isn't C/C++, or one with a database"] = function()
  project { [".git/HEAD"] = "ref: refs/heads/main", ["init.lua"] = "" }
  clangd.check_dir(root)
  project { ["app.sln"] = cpp_sln, ["compile_commands.json"] = gxx_entry }
  clangd.check_dir(root)
  eq(notes, {})
end

T["check_dir"]["silent for a C# solution: no C++ project, nothing for clangd"] = function()
  project { [".git/HEAD"] = "ref: refs/heads/main", ["Api.sln"] = cs_sln }
  clangd.check_dir(root)
  eq(notes, {})
  eq(clangd.solution(root), nil)
end

--- A .sln holding a C++ project and a .NET one, as CCICParsing.sln holds LibUtils.NET and the C# app using it.
---@param dotnet_project string the .NET project's path relative to the solution
---@return string
local function mixed_sln(dotnet_project)
  return table.concat({
    sln("Lib\\Lib.vcxproj"),
    ('Project("{FAE04EC0-301F-11D3-BF4B-00C04F79EFBC}") = "Api", "%s", "{7C2F3A1B-4D5E-4F60-9B0A-1D2E3F4A5B6C}"'):format(
      dotnet_project
    ),
    "EndProject",
  }, "\n")
end

T["check_dir"]["a solution with .NET projects too: no notice at startup; opening a C++ file still gives it"] = function()
  project { ["App.sln"] = mixed_sln("Api\\Api.csproj"), ["Lib/a.cpp"] = "" }
  clangd.check_dir(root)
  eq(notes, {})
  -- clangd starting for a C++ file of the solution: the usual notice, :VcxprojDatabase offered.
  clangd.command(root, { "no-such-clangd" })
  eq(#notes, 1)
  eq(notes[1]:find("write one from App.sln", 1, true) ~= nil, true)
end

T["check_dir"]["VB and F# projects count as .NET; a CMakeLists.txt beside the solution keeps the notice"] = function()
  project { ["App.sln"] = mixed_sln("Api\\Api.vbproj") }
  clangd.check_dir(root)
  project { ["App.sln"] = mixed_sln("Api\\Api.fsproj") }
  clangd.check_dir(root)
  eq(notes, {})
  project { ["App.sln"] = mixed_sln("Api\\Api.csproj"), ["CMakeLists.txt"] = "project(a)" }
  clangd.check_dir(root)
  eq(#notes, 1)
end

T["check_dir"]["a C# and a C++ solution side by side: the notice names the C++ one"] = function()
  project { ["Api.sln"] = cs_sln, ["App.sln"] = cpp_sln }
  clangd.check_dir(root)
  eq(#notes, 1)
  eq(notes[1]:find("write one from App.sln", 1, true) ~= nil, true)
end

T["command"]["unknown compiler: named in the notification"] = function()
  project { ["compile_commands.json"] = { { directory = "C:/w", file = "a.c", arguments = { "C:/tools/xcc.exe" } } } }
  local cmd = clangd.command(root, { "no-such-clangd" })
  eq(cmd, { "no-such-clangd", "--compile-commands-dir=" .. root })
  eq(#notes, 1)
  eq(notes[1]:find("C:/tools/xcc.exe", 1, true) ~= nil, true)
end

T["saved choice"] = MiniTest.new_set()

T["saved choice"]["wins over the automatic rules"] = function()
  project {
    ["build/compile_commands.json"] = gxx_entry,
    ["odd/place/compile_commands.json"] = gxx_entry,
  }
  eq(clangd.save(root, at("odd/place")), true)
  eq(clangd.find_database(root), at("odd/place"))
end

T["saved choice"]["refuses a folder without compile_commands.json"] = function()
  project { ["empty/readme.txt"] = "" }
  local ok, err = clangd.save(root, at("empty"))
  eq(ok, false)
  eq(err:find("no compile_commands.json", 1, true) ~= nil, true)
  eq(clangd.saved(root), nil)
end

T["root"] = MiniTest.new_set()

-- Root/ConTCP.sln builds Root/LibUtils, which has its own LibUtils.sln: the layout at work.
local nested = {
  ["app.sln"] = "",
  ["app/main.cpp"] = "",
  ["lib/lib.sln"] = "",
  ["lib/src/util.cpp"] = "",
  ["lib/src/util.h"] = "",
}

T["root"]["an inner solution without a database belongs to the outer root whose database lists its files"] = function()
  project(nested)
  project {
    ["db/compile_commands.json"] = {
      { directory = at("app"), file = "main.cpp", command = "cl.exe /c main.cpp" },
      { directory = at("lib/src"), file = "util.cpp", command = "cl.exe /c util.cpp" },
    },
  }
  eq(clangd.root(at("lib/src/util.cpp")), at("lib"))
  clangd.save(root, at("db"))
  eq(clangd.root(at("lib/src/util.cpp")), root)
  -- A header isn't in the database; its folder is, through util.cpp.
  eq(clangd.root(at("lib/src/util.h")), root)
  eq(clangd.root(at("app/main.cpp")), root)
end

T["root"]["an outer database that lists none of the inner files leaves the inner root"] = function()
  project(nested)
  project {
    ["db/compile_commands.json"] = {
      { directory = at("app"), file = "main.cpp", command = "cl.exe /c main.cpp" },
    },
  }
  clangd.save(root, at("db"))
  eq(clangd.root(at("lib/src/util.cpp")), at("lib"))
end

T["root"]["an inner root with its own database keeps it"] = function()
  project(nested)
  project {
    ["db/compile_commands.json"] = {
      { directory = at("lib/src"), file = "util.cpp", command = "cl.exe /c util.cpp" },
    },
    ["libdb/compile_commands.json"] = {
      { directory = at("lib/src"), file = "util.cpp", command = "cl.exe /c util.cpp" },
    },
  }
  clangd.save(root, at("db"))
  clangd.save(at("lib"), at("libdb"))
  eq(clangd.root(at("lib/src/util.cpp")), at("lib"))
end

-- In a child, through the real command and key, as you would use them.
T[":ClangdDatabase"] = function()
  local H = dofile("tests/helpers.lua")
  local child = MiniTest.new_child_neovim()
  H.start(child)
  project { ["db/compile_commands.json"] = gxx_entry }
  child.cmd("ClangdDatabase " .. at("db"))
  eq(child.lua_get([[require("utils.clangd").saved(vim.fn.getcwd())]]), at("db"))
  eq(
    child.lua_get([[vim.fn.maparg("<leader>cD", "n", false, true).desc]]),
    "Choose clangd's compile_commands.json folder"
  )
  child.stop()
end

-- vcvarsall.bat takes about 2 s. Here a batch line that waits about a second (ping) stands in for it, so no Visual
-- Studio is needed.
T["prepare"] = MiniTest.new_set()

--- A fresh msvc module whose vcvarsall.bat line waits about a second, sets MSVC_TEST and counts its runs.
---@return utils.msvc msvc, fun(): integer runs
local function slow_msvc()
  local msvc = dofile("lua/utils/msvc.lua")
  local runs = 0
  msvc.call_line = function()
    runs = runs + 1
    return "ping -n 2 127.0.0.1 >nul && set MSVC_TEST=1"
  end
  return msvc, function()
    return runs
  end
end

T["prepare"]["env_async: returns at once, runs vcvarsall once for callers at the same time, and fills env's cache"] = function()
  local msvc, runs = slow_msvc()
  local start = vim.uv.hrtime()
  local a = vim.async.run(msvc.env_async, "x64")
  local b = vim.async.run(msvc.env_async, "x64")
  local returned_ms = (vim.uv.hrtime() - start) / 1e6
  local env_a, env_b = a:wait(10000), b:wait(10000)
  eq(returned_ms < 300, true)
  eq({ env_a.MSVC_TEST, env_b.MSVC_TEST, runs() }, { "1", "1", 1 })
  eq({ msvc.env("x64").MSVC_TEST, runs() }, { "1", 1 })
end

T["prepare"]["env while env_async runs: waits for that run instead of starting another"] = function()
  local msvc, runs = slow_msvc()
  local task = vim.async.run(msvc.env_async, "x64")
  eq({ msvc.env("x64").MSVC_TEST, runs() }, { "1", 1 })
  eq(task:wait(10000).MSVC_TEST, "1")
end

-- In a child: after/lsp/clangd.lua's root_dir with the real config loaded, prepare stubbed to take 300 ms.
T["prepare"]["root_dir: returns at once and gives the root once prepare is done"] = function()
  local H = dofile("tests/helpers.lua")
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local result = child.lua(
    [[
    Utils.clangd.root = function() return "C:/project" end
    Utils.clangd.prepare = function() vim.async.sleep(300) end
    local config = dofile(... .. "/after/lsp/clangd.lua")
    local start = vim.uv.hrtime()
    local got
    config.root_dir(0, function(dir) got = { dir = dir, ms = (vim.uv.hrtime() - start) / 1e6 } end)
    local returned_ms = (vim.uv.hrtime() - start) / 1e6
    vim.wait(3000, function() return got ~= nil end)
    return { returned_fast = returned_ms < 100, dir = got and got.dir, after_prepare = got and got.ms >= 300 }
  ]],
    { H.root }
  )
  eq(result, { returned_fast = true, dir = "C:/project", after_prepare = true })
  child.stop()
end

T["check"] = MiniTest.new_set()

-- Real clangd 23.1 --check output, shortened: log lines, an error with no [code] (clangd's own log), an error in a
-- header reported on the #include's line, and one in the file. CRLF, as on Windows.
local check_output = table.concat({
  "I[11:14:50.307] Indexing headers...",
  "E[11:14:50.307] [pp_hash_error] Line 1: in included file: clang-cl path taken",
  "E[11:14:50.328] IncludeCleaner: Failed to get an entry for resolved path '' from include \"missing.h\"",
  "E[11:14:50.331] [undeclared_var_use] Line 2: use of undeclared identifier 'undefined_fn'",
  "I[11:14:50.331] All checks completed, 2 errors",
}, "\r\n")

T["check"]["parse: each diagnostic with its line and code, nothing from the log"] = function()
  eq(clangd.parse_check(check_output, "C:/w/a.cpp"), {
    { filename = "C:/w/a.cpp", lnum = 1, text = "in included file: clang-cl path taken [pp_hash_error]", type = "E" },
    {
      filename = "C:/w/a.cpp",
      lnum = 2,
      text = "use of undeclared identifier 'undefined_fn' [undeclared_var_use]",
      type = "E",
    },
  })
  eq(clangd.parse_check("I[11:14:50.331] All checks completed, 0 errors\n", "C:/w/a.cpp"), {})
end

T["fold_templates"] = MiniTest.new_set()

-- One of the errors :ClangdCheck listed at work (fmt 8 under clangd).
local fmt_error = "call to consteval function 'fmt::basic_format_string<char, fmt::detail::named_arg<char, tm &>, "
  .. "fmt::detail::named_arg<char, long long &>, fmt::detail::named_arg<char, const ContentType &>>"
  .. "::basic_format_string<std::basic_string_view<char>, 0>' is not a constant expression"

T["fold_templates"]["long argument lists fold to <…>, short ones stay"] = function()
  eq(
    clangd.fold_templates(fmt_error),
    "call to consteval function 'fmt::basic_format_string<…>::basic_format_string<…>' is not a constant expression"
  )
  eq(
    clangd.fold_templates("no viable conversion from 'std::vector<int>' to 'std::basic_string<char>'"),
    "no viable conversion from 'std::vector<int>' to 'std::basic_string<char>'"
  )
  -- Short at the top, long inside: the outer list is measured whole.
  eq(
    clangd.fold_templates("'std::map<std::basic_string<char>, std::vector<std::basic_string<char>>>' here"),
    "'std::map<…>' here"
  )
end

T["fold_templates"]["operators, comparisons and an unmatched < stay"] = function()
  for _, text in ipairs {
    "invalid operands to binary expression ('std::ostream' and 'Foo') in operator<<",
    "no match for operator< (operand types are 'Foo' and 'Foo')",
    "comparison of integers of different signs: 'a < b' and 'c <= d'",
    "shift count is negative: x << -1",
    "expected '>' after template<typename T",
  } do
    eq(clangd.fold_templates(text), text)
  end
end

T["fold_templates"]["inline: C/C++ buffers get the folded text with code and source; others the plugin's own"] = function()
  local cpp = vim.api.nvim_create_buf(false, true)
  vim.bo[cpp].filetype = "cpp"
  local lua = vim.api.nvim_create_buf(false, true)
  vim.bo[lua].filetype = "lua"
  local diagnostic = { bufnr = cpp, message = fmt_error, code = "invalid_consteval_call", source = "clang" }
  eq(
    clangd.inline_diagnostic(diagnostic),
    "call to consteval function 'fmt::basic_format_string<…>::basic_format_string<…>' is not a constant expression"
      .. " [invalid_consteval_call] (clang)"
  )
  diagnostic.bufnr = lua
  eq(clangd.inline_diagnostic(diagnostic), nil)
  vim.api.nvim_buf_delete(cpp, { force = true })
  vim.api.nvim_buf_delete(lua, { force = true })
end

T["fold_templates"]["the quickfix list from :ClangdCheck is folded too"] = function()
  local output = "E[11:14:50.331] [invalid_consteval_call] Line 9: " .. fmt_error .. "\r\n"
  eq(clangd.parse_check(output, "C:/w/a.cpp")[1].text, clangd.fold_templates(fmt_error) .. " [invalid_consteval_call]")
end

-- In a child, through the real plugin spec: tiny-inline-diagnostic's format is the one above.
T["fold_templates"]["tiny-inline-diagnostic formats with it"] = function()
  local H = dofile("tests/helpers.lua")
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local text = child.lua(
    [[
    local format = require("lazy.core.config").plugins["tiny-inline-diagnostic.nvim"].opts.options.format
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "cpp"
    return format { bufnr = buf, message = ..., source = "clang" }
  ]],
    { fmt_error }
  )
  child.stop()
  eq(text, clangd.fold_templates(fmt_error) .. " (clang)")
end

T["check"]["database files: relative to their directory, each once"] = function()
  project {
    ["build/compile_commands.json"] = {
      { directory = root .. "/src", file = "a.cpp", command = "cl /c a.cpp" },
      { directory = root, file = root .. "/src/b.cpp", command = "cl /c b.cpp" },
      { directory = root .. "/src", file = "a.cpp", command = "cl /c a.cpp /DOTHER" },
    },
  }
  eq(clangd.database_files(at("build")), { at("src/a.cpp"), at("src/b.cpp") })
end

T["check"]["every file checked, errors in the quickfix list, a clangd that fails named"] = function()
  -- A fake clangd: Neovim running a script that answers --check as clangd does. bad.cpp has an error, broken.cpp
  -- makes "clangd" fail without output, good.cpp is clean.
  project {
    ["fake-clangd.lua"] = [[
for _, a in ipairs(_G.arg) do
  local file = a:match("^%-%-check=(.*)$")
  if file and file:find("bad") then
    io.stderr:write("E[00:00:00.000] [pp_hash_error] Line 3: in included file: boom\n")
    os.exit(3)
  elseif file and file:find("broken") then
    os.exit(1)
  end
end]],
    ["compile_commands.json"] = {
      { directory = root, file = "good.cpp", command = "clang++ -c good.cpp" },
      { directory = root, file = "bad.cpp", command = "clang++ -c bad.cpp" },
      { directory = root, file = "broken.cpp", command = "clang++ -c broken.cpp" },
    },
  }
  local saved_base, saved_jobs = clangd.base, clangd.check_jobs
  clangd.base = { vim.v.progpath, "--clean", "--headless", "-l", at("fake-clangd.lua") }
  -- Fewer jobs than files, so the queue has to start the rest as each one ends.
  clangd.check_jobs = 2
  local function run()
    vim.fn.setqflist({}, "r", { title = "before", items = {} })
    clangd.check(root)
    local done = vim.wait(20000, function()
      return vim.fn.getqflist({ title = 0 }).title == "ClangdCheck " .. root
    end, 50)
    pcall(vim.cmd.cclose)
    return done
  end
  local first_done = run()
  local first_start, first_end = notes[1], notes[#notes]
  notes = {}
  local second_done = run()
  clangd.base, clangd.check_jobs = saved_base, saved_jobs
  eq(first_done, true)
  eq(second_done, true)
  local items = vim.tbl_map(function(item)
    return { vim.fs.normalize(vim.api.nvim_buf_get_name(item.bufnr)), item.lnum, item.text }
  end, vim.fn.getqflist())
  eq(items, { { at("bad.cpp"), 3, "in included file: boom [pp_hash_error]" } })
  -- The first run guesses (3 files x 4 s / 2 at a time) and says it takes a while; it says how long it took, and the
  -- second start uses that.
  eq(
    first_start,
    "ClangdCheck: 3 files in the background, 2 at a time. This takes a while: about 6 s, a first guess until a run"
      .. " here is timed"
  )
  eq(
    first_end:match("^ClangdCheck: 1 errors in 1 of 3 files %(%d+ s%)\nclangd didn't run on 1: broken%.cpp$") ~= nil,
    true
  )
  eq(
    notes[1]:match("^ClangdCheck: 3 files in the background, 2 at a time%. About %d+ s, going by the last run$") ~= nil,
    true
  )
end

T["check"]["duration: seconds under two minutes, else whole minutes"] = function()
  eq(clangd.duration(0.2), "1 s")
  eq(clangd.duration(44.6), "45 s")
  eq(clangd.duration(119), "119 s")
  eq(clangd.duration(130), "2 min")
  eq(clangd.duration(150), "3 min")
end

T["check"]["estimate: a guess before a first run, else the last run's seconds per file times the files"] = function()
  local saved_jobs = clangd.check_jobs
  clangd.check_jobs = 8
  -- 247 files at 4 s each, 8 at a time: the solution at work, about 2 min.
  eq({ clangd.check_estimate(root, 247) }, { 123.5, false })
  project { [".store/clangd-check-times.json"] = { [vim.fn.has("win32") == 1 and root:lower() or root] = 0.5 } }
  eq({ clangd.check_estimate(root, 10) }, { 5, true })
  eq({ clangd.check_estimate(at("other"), 10) }, { 5, false })
  clangd.check_jobs = saved_jobs
end

return T
