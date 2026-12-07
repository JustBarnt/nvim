-- Which MSBuild easy-dotnet's server loads, chosen once at startup from the projects in the folder Neovim opens in.
-- Visual Studio's MSBuild (easy-dotnet's server.use_visual_studio = true) is what builds .NET Framework projects
-- (old-style .csproj), but with it debugging any SDK-style project fails with "The type initializer for
-- 'Microsoft.Build.Shared.XMakeElements' threw an exception" (found 2026-12-03 with SDK 10 and SDK 11). easy-dotnet
-- can't debug .NET Framework projects either way; those are debugged in Visual Studio.
-- NVIM_DOTNET_MSBUILD=vs|sdk skips the detection, e.g. to debug an SDK-style project in a mixed solution. There is no
-- switch command: it would need easy-dotnet's internal options module (see the 5e-3 spec).

---@class utils.dotnet
local M = {}

-- Folders never searched for project files: build output, tooling and dependencies.
local skipped = { bin = true, obj = true, [".git"] = true, [".vs"] = true, node_modules = true }

--- A file's text, or nil when it can't be opened. Binary mode, so the text is exactly as on disk (CRLF kept).
---@param path string
---@return string?
local function read(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local text = file:read("*a")
  file:close()
  return text
end

--- True for an old-style (.NET Framework) project file: no Sdk on <Project> or anywhere else, and a
--- <TargetFrameworkVersion>. An SDK-style project targeting .NET Framework (net48) builds with the SDK's MSBuild, so
--- it doesn't count.
---@param path string
---@return boolean
function M.is_framework_project(path)
  local text = read(path)
  if not text then
    return false
  end
  -- Sdk="..." on <Project>, <Sdk Name="..."/>, or <Import Sdk="..."/> all make it SDK-style.
  if text:find("Sdk%s*=") or text:find("<Sdk%s") then
    return false
  end
  return text:find("<TargetFrameworkVersion>", 1, true) ~= nil
end

--- The .csproj files of the projects in `dir`: those its .sln and .slnx files list, which are the ones easy-dotnet
--- builds, or else every .csproj up to three folders deep.
---@param dir string
---@return string[]
function M.projects(dir)
  dir = vim.fs.normalize(dir)
  local found = {}
  for name, kind in vim.fs.dir(dir) do
    if kind == "file" and (name:match("%.sln$") or name:match("%.slnx$")) then
      -- .sln: Project("{guid}") = "Name", "src\App\App.csproj", "{guid}". .slnx: <Project Path="src/App/App.csproj" />.
      for rel in (read(vim.fs.joinpath(dir, name)) or ""):gmatch('"([^"]-%.csproj)"') do
        local path = vim.fs.normalize(vim.fs.joinpath(dir, (rel:gsub("\\", "/"))))
        if not vim.list_contains(found, path) then
          table.insert(found, path)
        end
      end
    end
  end
  if #found > 0 then
    return found
  end
  for name, kind in
    vim.fs.dir(dir, {
      depth = 3,
      skip = function(rel)
        return not skipped[vim.fs.basename(rel)]
      end,
    })
  do
    if kind == "file" and name:match("%.csproj$") then
      table.insert(found, vim.fs.joinpath(dir, name))
    end
  end
  return found
end

--- easy-dotnet's server.use_visual_studio for a project folder: the NVIM_DOTNET_MSBUILD override, else true when any
--- project there is .NET Framework. A mixed solution gets true, so its Framework projects build. The choice is left
--- in vim.g.dotnet_msbuild ("vs" or "sdk") so it can be checked with :echo g:dotnet_msbuild.
---@param dir string
---@return boolean
function M.use_visual_studio(dir)
  local override = vim.env.NVIM_DOTNET_MSBUILD
  local use
  if override == "vs" or override == "sdk" then
    use = override == "vs"
  else
    if override and override ~= "" then
      vim.notify("NVIM_DOTNET_MSBUILD must be vs or sdk, not " .. override, vim.log.levels.WARN)
    end
    use = vim.iter(M.projects(dir)):any(M.is_framework_project)
  end
  vim.g.dotnet_msbuild = use and "vs" or "sdk"
  return use
end

return M
