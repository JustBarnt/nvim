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
  project { ["app.sln"] = "", ["src/main.cpp"] = "int main() {}" }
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
  project { ["app.sln"] = "" }
  clangd.check_dir(root)
  eq(#notes, 1)
  eq(notes[1]:find("write one from app.sln", 1, true) ~= nil, true)
  -- clangd starting later for the same root says nothing more.
  clangd.command(root, { "no-such-clangd" })
  eq(#notes, 1)
end

T["check_dir"]["a solution in a repository's subfolder, Neovim started there: the repository's root, the solution named"] = function()
  project { [".git/HEAD"] = "ref: refs/heads/main", ["build/msw/wx.sln"] = "", ["src/a.cpp"] = "" }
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
  project { ["app.sln"] = "", ["compile_commands.json"] = gxx_entry }
  clangd.check_dir(root)
  eq(notes, {})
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

return T
