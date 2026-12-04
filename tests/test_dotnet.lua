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

return T
