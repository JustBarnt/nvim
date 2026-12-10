local dotnet = dofile("lua/utils/dotnet.lua")

local eq = MiniTest.expect.equality

local root ---@type string

---@param files table<string, string> relative path -> content
local function write(files)
  for rel, content in pairs(files) do
    local path = vim.fs.joinpath(root, rel)
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    vim.fn.writefile(vim.split(content, "\n"), path)
  end
end

-- What Visual Studio writes for a .NET Framework 4.8 console project, shortened.
local framework = [[
<?xml version="1.0" encoding="utf-8"?>
<Project ToolsVersion="15.0" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
  <Import Project="$(MSBuildExtensionsPath)\$(MSBuildToolsVersion)\Microsoft.Common.props" />
  <PropertyGroup>
    <TargetFrameworkVersion>v4.8</TargetFrameworkVersion>
  </PropertyGroup>
</Project>]]

local sdk = [[
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
</Project>]]

-- SDK-style, targeting .NET Framework: the SDK's MSBuild builds it.
local sdk_net48 = [[
<Project>
  <Sdk Name="Microsoft.NET.Sdk" />
  <PropertyGroup>
    <TargetFramework>net48</TargetFramework>
  </PropertyGroup>
</Project>]]

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      root = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(root, "p")
      vim.env.NVIM_DOTNET_MSBUILD = nil
    end,
    post_case = function()
      vim.fn.delete(root, "rf")
      vim.env.NVIM_DOTNET_MSBUILD = nil
    end,
  },
}

T["old-style is .NET Framework; SDK-style is not, even targeting net48"] = function()
  write { ["a.csproj"] = framework, ["b.csproj"] = sdk, ["c.csproj"] = sdk_net48 }
  eq(dotnet.is_framework_project(root .. "/a.csproj"), true)
  eq(dotnet.is_framework_project(root .. "/b.csproj"), false)
  eq(dotnet.is_framework_project(root .. "/c.csproj"), false)
  eq(dotnet.is_framework_project(root .. "/missing.csproj"), false)
end

T["projects come from the .sln and .slnx files when there are any"] = function()
  write {
    ["App.sln"] = [[Project("{FAE04EC0-301F-11D3-BF4B-00C04F79EFBC}") = "App", "src\App\App.csproj", "{1}"]],
    ["Tools.slnx"] = [[<Solution><Project Path="tools/Tool/Tool.csproj" /></Solution>]],
    ["src/App/App.csproj"] = sdk,
    ["tools/Tool/Tool.csproj"] = sdk,
    -- Not in a solution: left out.
    ["samples/Sample/Sample.csproj"] = framework,
  }
  local projects = dotnet.projects(root)
  table.sort(projects)
  eq(projects, { root .. "/src/App/App.csproj", root .. "/tools/Tool/Tool.csproj" })
  eq(dotnet.use_visual_studio(root), false)
end

T["without a solution, .csproj files up to three folders deep, build output skipped"] = function()
  write {
    ["src/App/App.csproj"] = sdk,
    ["src/App/bin/Debug/Copy.csproj"] = framework,
    ["src/App/obj/Copy.csproj"] = framework,
    ["a/b/c/d/TooDeep.csproj"] = framework,
  }
  eq(dotnet.projects(root), { root .. "/src/App/App.csproj" })
end

T["Visual Studio's MSBuild when any project is .NET Framework"] = function()
  write { ["Old/Old.csproj"] = framework }
  eq(dotnet.use_visual_studio(root), true)
  eq(vim.g.dotnet_msbuild, "vs")

  write { ["New/New.csproj"] = sdk }
  eq(dotnet.use_visual_studio(root), true)

  vim.fn.delete(root .. "/Old", "rf")
  eq(dotnet.use_visual_studio(root), false)
  eq(vim.g.dotnet_msbuild, "sdk")
end

T["no projects: the SDK's MSBuild"] = function()
  eq(dotnet.use_visual_studio(root), false)
end

T["NVIM_DOTNET_MSBUILD overrides the detection; anything else warns and is ignored"] = function()
  write { ["Old/Old.csproj"] = framework }
  vim.env.NVIM_DOTNET_MSBUILD = "sdk"
  eq(dotnet.use_visual_studio(root), false)

  vim.fn.delete(root .. "/Old", "rf")
  vim.env.NVIM_DOTNET_MSBUILD = "vs"
  eq(dotnet.use_visual_studio(root), true)

  local warnings = {}
  local notify = vim.notify
  vim.notify = function(msg)
    table.insert(warnings, msg)
  end
  vim.env.NVIM_DOTNET_MSBUILD = "visualstudio"
  local use = dotnet.use_visual_studio(root)
  vim.notify = notify
  eq(use, false)
  eq(#warnings, 1)
end

-- Roslyn's environment ------------------------------------------------------------------------------------------------

T["roslyn_env: SolutionDir as Visual Studio passes it when the root holds a solution; the targets file always"] = function()
  write { ["App.sln"] = "", ["App/App.csproj"] = framework }
  local env = dotnet.roslyn_env(root, { KEEP = "1" })
  eq(env.SolutionDir, (root:gsub("/", "\\")) .. "\\")
  eq(env.KEEP, "1")
  eq(env.CustomAfterMicrosoftCommonTargets, (dotnet.cppcli_targets:gsub("/", "\\")))
  eq(vim.uv.fs_stat(dotnet.cppcli_targets) ~= nil, true)
  -- A project folder (no solution) or no root: no SolutionDir, as MSBuild would have none.
  eq(dotnet.roslyn_env(root .. "/App").SolutionDir, nil)
  eq(dotnet.roslyn_env(nil).SolutionDir, nil)
  write { ["Next/Next.slnx"] = "" }
  eq(dotnet.roslyn_env(root .. "/Next/").SolutionDir, (root:gsub("/", "\\")) .. "\\Next\\")
end

T["wrap_roslyn: the command starts as Neovim would start it, with the environment added and recorded"] = function()
  write { ["App.sln"] = "" }
  local name = "nvim_test_roslyn"
  vim.lsp.config(name, { cmd = { "roslyn", "--stdio" }, cmd_env = { KEEP = "1" } })
  local started, recorded
  local start, lsp_module = vim.lsp.rpc.start, package.loaded["utils.lsp"]
  vim.lsp.rpc.start = function(cmd, _, params)
    started = { cmd = cmd, params = params }
    return "rpc"
  end
  package.loaded["utils.lsp"] = {
    record = function(...)
      recorded = { ... }
    end,
  }
  local ok, err = pcall(function()
    eq(dotnet.wrap_roslyn(name), true)
    -- Wrapped once: the command is a function now, so a second call changes nothing.
    eq(dotnet.wrap_roslyn(name), false)
    local config = vim.lsp.config[name]
    eq(type(config.cmd), "function")
    eq(config.cmd({}, vim.tbl_extend("force", config, { root_dir = root })), "rpc")
  end)
  vim.lsp.rpc.start, package.loaded["utils.lsp"] = start, lsp_module
  -- vim.lsp.config takes no nil: an empty config leaves the test's client without a command.
  vim.lsp.config[name] = {}
  assert(ok, err)
  local env = started.params.env
  eq(started.cmd, { "roslyn", "--stdio" })
  eq(started.params.cwd, root)
  eq({ env.KEEP, env.SolutionDir }, { "1", (root:gsub("/", "\\")) .. "\\" })
  eq(recorded, { name, root, { "roslyn", "--stdio" }, env })
  -- An unknown client: nothing to wrap.
  eq(dotnet.wrap_roslyn("nvim_test_missing"), false)
end

T["is_dotnet_dir: a solution or project file in the folder itself, not deeper"] = function()
  eq(dotnet.is_dotnet_dir(root), false)
  write { ["src/App/App.csproj"] = sdk }
  eq(dotnet.is_dotnet_dir(root), false)
  write { ["App.SLN"] = "" }
  eq(dotnet.is_dotnet_dir(root), true)
end

-- easy-dotnet loads only where .NET is: at startup it loaded nvim-dap and its UI too (48 ms with nvim-dap-ui).
T["easy-dotnet loads on :cd into a .NET folder or a C# file, not elsewhere"] = function()
  local H = dofile("tests/helpers.lua")
  local child = MiniTest.new_child_neovim()
  H.start(child)
  write { ["plain/readme.txt"] = "", ["app/App.csproj"] = sdk, ["code/Program.cs"] = "class P {}" }
  local loaded = [[return (function(name)
    local p = require("lazy.core.config").plugins[name]
    return p ~= nil and p._.loaded ~= nil
  end)(...)]]
  local function state()
    return { dotnet = child.lua(loaded, { "easy-dotnet.nvim" }), dap = child.lua(loaded, { "nvim-dap" }) }
  end
  eq(state(), { dotnet = false, dap = false })
  child.cmd("cd " .. vim.fn.fnameescape(root .. "/plain"))
  eq(state(), { dotnet = false, dap = false })
  child.cmd("cd " .. vim.fn.fnameescape(root .. "/app"))
  eq(state(), { dotnet = true, dap = true })
  child.stop()

  H.start(child)
  child.cmd("edit " .. vim.fn.fnameescape(root .. "/code/Program.cs"))
  eq(child.lua(loaded, { "easy-dotnet.nvim" }), true)
  child.stop()
end

-- blink loads a listed source's module before asking whether it's enabled: easy-dotnet's would load easy-dotnet.
T["blink lists easy-dotnet's source only in project files"] = function()
  -- lua/utils/blink.lua reads the Utils global, which init.lua sets.
  _G.Utils = _G.Utils or require("utils")
  local blink = dofile("lua/utils/blink.lua")
  local function sources_for(name)
    vim.cmd("enew")
    vim.api.nvim_buf_set_name(0, vim.fs.joinpath(root, name))
    local list = blink.sources.default()
    vim.cmd("bwipeout!")
    return vim.list_contains(list, "easy-dotnet")
  end
  eq({ sources_for("App.csproj"), sources_for("Lib.fsproj"), sources_for("data.xml"), sources_for("init.lua") }, {
    true,
    true,
    false,
    false,
  })
end

-- vim.lsp.start attaches the current buffer unless told not to: a preload at VimEnter attached any file, or the empty
-- start buffer, and Roslyn failed every diagnostic pull for it.
T["preload_roslyn: starts Roslyn at the chosen solution's folder, attached to no buffer"] = function()
  local start, saved_config = vim.lsp.start, vim.lsp.config["nvim_test_roslyn"]
  local calls = {}
  vim.lsp.start = function(config, opts)
    table.insert(calls, { root_dir = config.root_dir, name = config.name, attach = (opts or {}).attach })
  end
  package.loaded["easy-dotnet.current_solution"] = {
    try_get_selected_solution = function()
      return "C:/work/App/App.slnx"
    end,
  }
  vim.lsp.config("nvim_test_roslyn", { cmd = { "roslyn" }, name = "nvim_test_roslyn" })
  local ok, err = pcall(dotnet.preload_roslyn, "nvim_test_roslyn")
  vim.lsp.start = start
  package.loaded["easy-dotnet.current_solution"] = nil
  vim.lsp.config("nvim_test_roslyn", saved_config or {})
  eq({ ok, err }, { true, nil })
  eq(calls, { { root_dir = "C:/work/App", name = "nvim_test_roslyn", attach = false } })
end

T["the config wraps easy-dotnet's Roslyn command, and easy-dotnet's internal preload still exists"] = function()
  local H = dofile("tests/helpers.lua")
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local got = child.lua([[
    require("lazy").load { plugins = { "easy-dotnet.nvim" } }
    return {
      cmd = type(vim.lsp.config.easy_dotnet.cmd),
      -- Internal (lua/utils/dotnet.lua's preload_roslyn): a failure here after an easy-dotnet update means Roslyn
      -- no longer preloads, only starts with the first C# file.
      preload = type(require("easy-dotnet.current_solution").try_get_selected_solution),
    }
  ]])
  child.stop()
  eq(got, { cmd = "function", preload = "function" })
end

--- Visual Studio's MSBuild.exe and whether it can build C++/CLI, else nil and why not.
---@return string? msbuild, string? reason
local function vs_msbuild()
  local vswhere = vim.fs.joinpath(vim.env["ProgramFiles(x86)"] or "", "Microsoft Visual Studio/Installer/vswhere.exe")
  if not vim.uv.fs_stat(vswhere) then
    return nil, "no Visual Studio"
  end
  local r = vim
    .system({
      vswhere,
      "-latest",
      "-requires",
      "Microsoft.VisualStudio.Component.VC.CLI.Support",
      "-property",
      "installationPath",
    })
    :wait()
  local install = vim.trim(r.stdout or "")
  if install == "" then
    return nil, "no Visual Studio with C++/CLI support"
  end
  return vim.fs.joinpath(install, "MSBuild/Current/Bin/amd64/MSBuild.exe")
end

T["the targets file: a C++/CLI project reference becomes the built assembly, given SolutionDir"] = function()
  local msbuild, why = vs_msbuild()
  if not msbuild then
    MiniTest.skip(why)
  end
  -- The work layout, small: the C++/CLI project imports company props relative to $(SolutionDir), and its output
  -- folder hangs off it. The assembly needn't be real: the target only checks it exists.
  write {
    [".props/company.props"] = "<Project />",
    ["Lib/Lib.vcxproj"] = [[
<Project DefaultTargets="Build" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
  <ItemGroup Label="ProjectConfigurations">
    <ProjectConfiguration Include="Debug|x64"><Configuration>Debug</Configuration><Platform>x64</Platform></ProjectConfiguration>
  </ItemGroup>
  <PropertyGroup Label="Globals">
    <ProjectGuid>{7B1C0A10-1111-4C2A-9F00-000000000001}</ProjectGuid>
    <Keyword>ManagedCProj</Keyword>
    <TargetFrameworkVersion>v4.7.2</TargetFrameworkVersion>
  </PropertyGroup>
  <Import Project="$(VCTargetsPath)\Microsoft.Cpp.Default.props" />
  <Import Project="$(SolutionDir).props\company.props" />
  <PropertyGroup Label="Configuration">
    <ConfigurationType>DynamicLibrary</ConfigurationType>
    <PlatformToolset>$(DefaultPlatformToolset)</PlatformToolset>
    <CLRSupport>true</CLRSupport>
  </PropertyGroup>
  <Import Project="$(VCTargetsPath)\Microsoft.Cpp.props" />
  <Import Project="$(VCTargetsPath)\Microsoft.Cpp.targets" />
</Project>]],
    ["App/App.csproj"] = [[
<Project ToolsVersion="15.0" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
  <PropertyGroup>
    <Configuration>Debug</Configuration>
    <Platform>x64</Platform>
    <OutputType>Exe</OutputType>
    <TargetFrameworkVersion>v4.7.2</TargetFrameworkVersion>
    <OutputPath>bin\</OutputPath>
  </PropertyGroup>
  <ItemGroup>
    <ProjectReference Include="..\Lib\Lib.vcxproj" />
  </ItemGroup>
  <Import Project="$(MSBuildToolsPath)\Microsoft.CSharp.targets" />
</Project>]],
    ["x64/Debug/Lib.dll"] = "",
  }

  --- ReferencePath of a design-time build as Roslyn runs it, with this environment.
  ---@param env table<string, string>
  ---@return string[]
  local function references(env)
    local r = vim
      .system({
        msbuild,
        "App.csproj",
        "-nologo",
        "-t:ResolveReferences",
        "-p:DesignTimeBuild=true",
        "-p:BuildingInsideVisualStudio=true",
        "-getItem:ReferencePath",
      }, { cwd = root .. "/App", env = env, text = true })
      :wait()
    local ok, data = pcall(vim.json.decode, r.stdout or "")
    assert(ok, "MSBuild output: " .. (r.stdout or "") .. (r.stderr or ""))
    return vim.tbl_map(function(item)
      return vim.fs.normalize(item.Identity):lower()
    end, data.Items and data.Items.ReferencePath or {})
  end

  local lib = (root .. "/x64/Debug/Lib.dll"):lower()
  local with = references(dotnet.roslyn_env(root, {}))
  eq(vim.tbl_contains(with, lib), false) -- no solution file in root yet: no SolutionDir, nothing added
  write { ["S.sln"] = "" }
  with = references(dotnet.roslyn_env(root, {}))
  eq(vim.tbl_contains(with, lib), true)
end

return T
