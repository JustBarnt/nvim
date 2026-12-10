-- compile_commands.json from Visual Studio projects (lua/utils/vcxproj.lua): reading solutions and projects, the
-- conversion of MSBuild's output, remembering the configuration, the stale notice and clangd's root. No MSBuild needed:
-- the conversion runs on JSON shaped as MSBuild's -getItem output.
local H = dofile("tests/helpers.lua")
local clangd = require("utils.clangd")
local vcx = require("utils.vcxproj")

local eq = MiniTest.expect.equality

local dir, saved_store, saved_clangd_store
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      dir = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(dir, "p")
      saved_store = vcx.store_file
      vcx.store_file = dir .. "/configs.json"
      -- solution_for reads clangd's saved databases: a temporary file here too, never the real state folder.
      saved_clangd_store = clangd.store_file
      clangd.store_file = dir .. "/clangd-databases.json"
    end,
    post_case = function()
      vcx.store_file = saved_store
      clangd.store_file = saved_clangd_store
      vim.fn.delete(dir, "rf")
    end,
  },
}

---@param path string
---@param lines string[]
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end

--- A .vcxproj declaring these Configuration|Platform pairs.
local function project(path, configs)
  local lines = { "<Project>", "  <ItemGroup>" }
  for _, c in ipairs(configs) do
    table.insert(lines, '    <ProjectConfiguration Include="' .. c .. '">')
  end
  vim.list_extend(lines, { "  </ItemGroup>", "</Project>" })
  write(path, lines)
end

T["projects of a .sln: C++ projects only, paths from the solution's folder"] = function()
  write(dir .. "/app.sln", {
    -- A byte order mark, as Visual Studio writes.
    "\239\187\191",
    'Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "app", "src\\app\\app.vcxproj", "{01}"',
    "EndProject",
    'Project("{FAE04EC0-301F-11D3-BF4B-00C04F79EFBC}") = "tool", "tool\\tool.csproj", "{02}"',
    'Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "core", "core.vcxproj", "{03}"',
  })
  eq(vcx.projects(dir .. "/app.sln"), { dir .. "/src/app/app.vcxproj", dir .. "/core.vcxproj" })
end

T["projects of a .slnx"] = function()
  write(dir .. "/app.slnx", {
    "<Solution>",
    '  <Project Path="app.vcxproj" Type="8bc9ceb8-8b4a-11d0-8d11-00a0c91bc942" Id="1">',
    '    <BuildDependency Project="libs\\core.vcxproj"/>',
    "  </Project>",
    '  <Project Path="libs\\core.vcxproj" Id="2"/>',
    '  <Project Path="tool\\tool.csproj"/>',
    "</Solution>",
  })
  eq(vcx.projects(dir .. "/app.slnx"), { dir .. "/app.vcxproj", dir .. "/libs/core.vcxproj" })
end

T["configurations: every one the projects declare, in order, once"] = function()
  project(dir .. "/a.vcxproj", { "Debug|x64", "Release|x64" })
  project(dir .. "/b.vcxproj", { "Debug|x64", "Debug|Win32" })
  eq(vcx.configurations { dir .. "/a.vcxproj", dir .. "/b.vcxproj" }, { "Debug|x64", "Release|x64", "Debug|Win32" })
  eq(vcx.has_configuration(dir .. "/b.vcxproj", "Release|x64"), false)
end

T["solution configurations: the solution's own names, which MSBuild builds a solution with"] = function()
  write(dir .. "/app.sln", {
    "Global",
    "\tGlobalSection(SolutionConfigurationPlatforms) = preSolution",
    "\t\tDebug|x64 = Debug|x64",
    "\t\tDLL Release|x86 = DLL Release|x86",
    "\tEndGlobalSection",
    "\tGlobalSection(ProjectConfigurationPlatforms) = postSolution",
    "\t\t{01}.Debug|x64.ActiveCfg = Debug|x64",
    "\tEndGlobalSection",
    "EndGlobal",
  })
  eq(vcx.solution_configurations(dir .. "/app.sln"), { "Debug|x64", "DLL Release|x86" })
  write(dir .. "/app.slnx", {
    "<Solution>",
    "  <Configurations>",
    '    <BuildType Name="Debug"/>',
    '    <BuildType Name="Release"/>',
    '    <Platform Name="x64"/>',
    "  </Configurations>",
    "</Solution>",
  })
  eq(vcx.solution_configurations(dir .. "/app.slnx"), { "Debug|x64", "Release|x64" })
  project(dir .. "/a.vcxproj", { "Debug|Win32" })
  eq(vcx.solution_configurations(dir .. "/a.vcxproj"), { "Debug|Win32" })
end

T["convert"] = MiniTest.new_set()

-- Shaped as MSBuild's output for -getProperty IncludePath, VCToolsInstallDir, PlatformTarget, IntDir, ProjectDir and
-- -getItem.
local msbuild_json = {
  Properties = {
    IncludePath = "C:\\VS\\MSVC\\include;;C:\\Kits\\ucrt\\;",
    VCToolsInstallDir = "C:\\VS\\VC\\Tools\\MSVC\\14.51.36231\\",
    PlatformTarget = "Win32",
    IntDir = "Debug\\",
    ProjectDir = "D:\\proj\\",
  },
  Items = {
    ClCommandLines = {
      { Identity = "/c /I..\\inc /D APP", WorkingDirectory = "D:\\proj\\", Files = "D:\\proj\\a.cpp;D:\\proj\\b.c" },
      { Identity = "/c /Yc", WorkingDirectory = "D:\\proj\\", Files = "D:\\proj\\pch.cpp" },
      -- FxCompile (HLSL) groups come in the same item list.
      { Identity = "/T ps_5_0", WorkingDirectory = "D:\\proj\\", Files = "D:\\proj\\shader.hlsl" },
    },
    CustomBuild = {
      -- CMake's rerun rule: writes a stamp, no code.
      { Identity = "CMakeLists.txt", Outputs = "D:\\proj\\build\\generate.stamp" },
      { Identity = "setup.h.in", Outputs = "D:\\proj\\lib\\wx\\setup.h" },
    },
    QtMoc = { { Identity = "window.h" }, { Identity = "dialog.h" } },
  },
}

T["convert"]["one entry per C/C++ file, with cl.exe's path, IntDir and IncludePath as system headers"] = function()
  local result = vcx.convert(msbuild_json)
  eq(
    vim.tbl_map(function(e)
      return e.file
    end, result.entries),
    { "D:\\proj\\a.cpp", "D:\\proj\\b.c", "D:\\proj\\pch.cpp" }
  )
  eq(result.entries[1].directory, "D:\\proj\\")
  eq(
    result.entries[1].command,
    '"C:/VS/VC/Tools/MSVC/14.51.36231/bin/Hostx64/x86/cl.exe" -m32 -D__clang_analyzer__ /c /I..\\inc /D APP '
      .. '/I"D:\\proj\\Debug" /imsvc"C:\\VS\\MSVC\\include" /imsvc"C:\\Kits\\ucrt" "D:\\proj\\a.cpp"'
  )
end

T["convert"]["int_dir: IntDir under the project's folder, an absolute one as it is, none without it"] = function()
  eq(vcx.int_dir { IntDir = "Debug\\", ProjectDir = "D:\\proj\\" }, "D:\\proj\\Debug")
  eq(vcx.int_dir { IntDir = "x64\\Debug\\", ProjectDir = "D:\\proj" }, "D:\\proj\\x64\\Debug")
  eq(vcx.int_dir { IntDir = "D:\\obj\\lib\\", ProjectDir = "D:\\proj\\" }, "D:\\obj\\lib")
  eq(vcx.int_dir { IntDir = "\\\\server\\obj\\", ProjectDir = "D:\\proj\\" }, "\\\\server\\obj")
  eq(vcx.int_dir { IntDir = "", ProjectDir = "D:\\proj\\" }, nil)
  eq(vcx.int_dir { IntDir = "Debug\\" }, nil)
  -- Without one, the command has no /I for it.
  local json = vim.deepcopy(msbuild_json)
  json.Properties.IntDir = nil
  eq(vcx.convert(json).entries[1].command:find('/I"', 1, true), nil)
end

T["convert"]["counts the steps that generate code, not CMake's rerun rule"] = function()
  eq(vcx.convert(msbuild_json).generators, { CustomBuild = 1, QtMoc = 2 })
end

T["msbuild_command: the Solution* properties Visual Studio sets, so $(SolutionDir) imports resolve"] = function()
  local cmd = vcx.msbuild_command("msbuild.exe", "D:/x/app/lib/lib.vcxproj", "D:/x/app/app.sln", "Debug|Win32")
  local props = vim.tbl_filter(function(arg)
    return arg:match("^%-p:") ~= nil
  end, cmd)
  eq(props, {
    "-p:Configuration=Debug",
    "-p:Platform=Win32",
    "-p:SolutionDir=D:\\x\\app\\",
    "-p:SolutionPath=D:\\x\\app\\app.sln",
    "-p:SolutionName=app",
    "-p:SolutionFileName=app.sln",
    "-p:SolutionExt=.sln",
  })
  eq(vim.list_slice(cmd, 1, 2), { "msbuild.exe", "D:/x/app/lib/lib.vcxproj" })
  local slnx = vcx.msbuild_command("msbuild.exe", "p.vcxproj", "D:/x/app/app.slnx", "Debug|x64")
  eq(vim.tbl_contains(slnx, "-p:SolutionExt=.slnx"), true)
end

T["convert"]["x64 and ARM64 targets get their own cl.exe folder"] = function()
  eq(vcx.compiler { VCToolsInstallDir = "C:\\T\\", PlatformTarget = "x64" }, "C:/T/bin/Hostx64/x64/cl.exe")
  eq(vcx.compiler { VCToolsInstallDir = "C:\\T\\", PlatformTarget = "ARM64" }, "C:/T/bin/Hostx64/arm64/cl.exe")
end

--- The flags convert puts between cl.exe and the project's own flags, for a platform.
---@param platform string
---@return string
local function head_flags(platform)
  local json = vim.deepcopy(msbuild_json)
  json.Properties.PlatformTarget = platform
  return vcx.convert(json).entries[1].command:match('^"[^"]+" (.-) /c ')
end

T["convert"]["-m32 for a 32-bit target only (clang's default is x86_64), -D__clang_analyzer__ for every one"] = function()
  eq(head_flags("Win32"), "-m32 -D__clang_analyzer__")
  eq(head_flags("x86"), "-m32 -D__clang_analyzer__")
  eq(head_flags("x64"), "-D__clang_analyzer__")
  eq(head_flags("ARM64"), "-D__clang_analyzer__")
end

T["the configuration is remembered by path, and by name for the same solution elsewhere"] = function()
  vcx.remember("D:/work/app/app.sln", "Release|x64")
  eq(vcx.remembered("d:\\WORK\\app\\app.sln"), "Release|x64")
  eq(vcx.remembered("C:/home/checkout/app.sln"), "Release|x64")
  eq(vcx.remembered("C:/home/checkout/other.sln"), nil)
end

T["status: the buffer's solution's configuration, once one is picked"] = function()
  write(dir .. "/app/app.sln", {})
  write(dir .. "/app/src/main.cpp", { "int main() {}" })
  write(dir .. "/loose/main.cpp", { "int main() {}" })
  local loose = vim.fn.bufadd(dir .. "/loose/main.cpp")
  eq(vcx.status(loose), nil)
  local buf = vim.fn.bufadd(dir .. "/app/src/main.cpp")
  -- Looked up before the pick: remember clears what was cached, so the pick shows at once.
  eq(vcx.status(buf), nil)
  vcx.remember(dir .. "/app/app.sln", "Debug|Win32")
  eq(vcx.status(buf), "Debug|Win32")
  eq(vcx.solution_for(buf), dir .. "/app/app.sln")
  vim.api.nvim_buf_delete(buf, { force = true })
  vim.api.nvim_buf_delete(loose, { force = true })
end

T["status: of two solutions in a folder, the one with a configuration"] = function()
  write(dir .. "/app/a.sln", {})
  write(dir .. "/app/b.sln", {})
  write(dir .. "/app/main.cpp", { "int main() {}" })
  local buf = vim.fn.bufadd(dir .. "/app/main.cpp")
  eq(vcx.solution_for(buf), nil)
  vcx.remember(dir .. "/app/b.sln", "Release|x64")
  eq(vcx.solution_for(buf), dir .. "/app/b.sln")
  eq(vcx.status(buf), "Release|x64")
  vim.api.nvim_buf_delete(buf, { force = true })
end

T["solution_configuration: the solution's configuration that builds the project's"] = function()
  write(dir .. "/app.sln", {
    "Global",
    "\tGlobalSection(SolutionConfigurationPlatforms) = preSolution",
    "\t\tDebug|x86 = Debug|x86",
    "\t\tRelease|x64 = Release|x64",
    "\tEndGlobalSection",
    "\tGlobalSection(ProjectConfigurationPlatforms) = postSolution",
    "\t\t{AAAA}.Debug|x86.ActiveCfg = Debug|Win32\r",
    "\t\t{AAAA}.Debug|x86.Build.0 = Debug|Win32\r",
    "\t\t{AAAA}.Release|x64.ActiveCfg = Release|x64\r",
    "\tEndGlobalSection",
    "EndGlobal",
  })
  eq(vcx.solution_configuration(dir .. "/app.sln", "Debug|Win32"), "Debug|x86")
  eq(vcx.solution_configuration(dir .. "/app.sln", "debug|win32"), "Debug|x86")
  eq(vcx.solution_configuration(dir .. "/app.sln", "Release|x64"), "Release|x64")
  eq(vcx.solution_configuration(dir .. "/app.sln", "Release|Win32"), nil)

  -- A .slnx maps x86 to Win32 by default; other platforms by name.
  write(dir .. "/app.slnx", {
    "<Solution>",
    "  <Configurations>",
    '    <BuildType Name="Debug" />',
    '    <Platform Name="x86" />',
    '    <Platform Name="x64" />',
    "  </Configurations>",
    "</Solution>",
  })
  eq(vcx.solution_configuration(dir .. "/app.slnx", "Debug|Win32"), "Debug|x86")
  eq(vcx.solution_configuration(dir .. "/app.slnx", "Debug|x64"), "Debug|x64")
  eq(vcx.solution_configuration(dir .. "/app.slnx", "Release|x64"), nil)

  -- A project on its own builds its own configurations.
  project(dir .. "/lib.vcxproj", { "Debug|Win32" })
  eq(vcx.solution_configuration(dir .. "/lib.vcxproj", "Debug|Win32"), "Debug|Win32")
  eq(vcx.solution_configuration(dir .. "/lib.vcxproj", "Debug|x64"), nil)
end

T["status: a library inside a bigger solution shows the bigger one's configuration"] = function()
  -- Root/ConTCP.sln builds Root/LibUtils, which has its own LibUtils.sln: the layout at work.
  write(dir .. "/ConTCP.sln", {})
  write(dir .. "/LibUtils/LibUtils.sln", {})
  write(dir .. "/LibUtils/src/util.cpp", { "int f() { return 0; }" })
  write(dir .. "/db/compile_commands.json", {
    vim.json.encode {
      { directory = dir .. "/LibUtils/src", file = "util.cpp", command = "cl.exe /c util.cpp" },
    },
  })
  write(dir .. "/db/vcxproj.json", { vim.json.encode { solution = dir .. "/ConTCP.sln", config = "Debug|Win32" } })
  vcx.remember(dir .. "/ConTCP.sln", "Debug|Win32")
  clangd.save(dir, dir .. "/db")
  local buf = vim.fn.bufadd(dir .. "/LibUtils/src/util.cpp")
  eq(vcx.solution_for(buf), dir .. "/ConTCP.sln")
  eq(vcx.status(buf), "Debug|Win32")
  vim.api.nvim_buf_delete(buf, { force = true })
end

T["one database folder per solution path"] = function()
  local a, b = vcx.database_dir("D:/work/app/app.sln"), vcx.database_dir("C:/home/app/app.sln")
  eq(a ~= b, true)
  eq(vcx.database_dir("d:\\WORK\\app\\app.sln"), a)
  eq(vim.fs.basename(a):match("^app%-") ~= nil, true)
end

T["stale: projects changed after the database was written"] = function()
  project(dir .. "/a.vcxproj", { "Debug|x64" })
  project(dir .. "/b.vcxproj", { "Debug|x64" })
  write(dir .. "/db/compile_commands.json", { "[]" })
  write(dir .. "/db/vcxproj.json", { vim.json.encode { projects = { dir .. "/a.vcxproj", dir .. "/b.vcxproj" } } })
  local db_time = vim.uv.fs_stat(dir .. "/db/compile_commands.json").mtime.sec
  vim.uv.fs_utime(dir .. "/a.vcxproj", db_time - 10, db_time - 10)
  vim.uv.fs_utime(dir .. "/b.vcxproj", db_time + 10, db_time + 10)
  eq(vcx.stale(dir .. "/db"), { "b.vcxproj" })
  -- A database this command didn't write has nothing to compare.
  eq(vcx.stale(dir), {})
end

T["root: the solution's marker, else its folder; clangd's root_dir agrees"] = function()
  write(dir .. "/repo/.git/HEAD", { "ref: refs/heads/main" })
  write(dir .. "/repo/src/app.sln", {})
  write(dir .. "/loose/app.sln", {})
  write(dir .. "/loose/main.cpp", { "int main() {}" })
  eq(vcx.root(dir .. "/repo/src/app.sln"), dir .. "/repo")
  eq(vcx.root(dir .. "/loose/app.sln"), dir .. "/loose")
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local root = child.lua(
    [[
    vim.cmd.edit(...)
    local found
    vim.lsp.config.clangd.root_dir(vim.api.nvim_get_current_buf(), function(r) found = r end)
    -- root_dir gives the root once Utils.clangd.prepare is done, on a later turn of the event loop.
    vim.wait(2000, function() return found ~= nil end)
    return found
  ]],
    { dir .. "/loose/main.cpp" }
  )
  child.stop()
  eq(vim.fs.normalize(root), dir .. "/loose")
end

return T
