-- Which MSBuild easy-dotnet's server loads, chosen once at startup from the projects in the folder Neovim opens in.
-- Visual Studio's MSBuild (easy-dotnet's server.use_visual_studio = true) is what builds .NET Framework projects
-- (old-style .csproj), but with it debugging any SDK-style project fails with "The type initializer for
-- 'Microsoft.Build.Shared.XMakeElements' threw an exception" (found 2026-12-03 with SDK 10 and SDK 11). easy-dotnet
-- can't debug .NET Framework projects either way; those are debugged in Visual Studio.
-- NVIM_DOTNET_MSBUILD=vs|sdk skips the detection, e.g. to debug an SDK-style project in a mixed solution. There is no
-- switch command: it would need easy-dotnet's internal options module (see the 5e-3 spec).
--
-- Also Roslyn's environment (M.roslyn_env, M.wrap_roslyn): Roslyn loads each project on its own, without the
-- solution, so $(SolutionDir) is what MSBuild guesses (a C++ project's own folder, *Undefined* for C#) instead of what
-- Visual Studio passes. Docs: docs/features/csharp.md.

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

--- Whether `dir` itself holds a solution or project file (.sln, .slnx, .csproj, .fsproj, .vbproj): one read of the
--- folder, no deeper. lua/plugins/lsp/easy-dotnet.lua loads easy-dotnet at startup, and on :cd, only where this holds.
---@param dir string
---@return boolean
function M.is_dotnet_dir(dir)
  for name, kind in vim.fs.dir(dir) do
    if kind == "file" then
      local ext = name:match("%.(%w+)$")
      ext = ext and ext:lower()
      if ext == "sln" or ext == "slnx" or ext == "csproj" or ext == "fsproj" or ext == "vbproj" then
        return true
      end
    end
  end
  return false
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

-- Roslyn's environment ------------------------------------------------------------------------------------------------

-- The MSBuild file that gives C# projects their C++/CLI references in Roslyn (its comment says how).
M.cppcli_targets = vim.fs.joinpath(vim.fn.stdpath("config"), "msbuild", "cppcli-references.targets")

--- The environment Roslyn starts with for a root: `base` (the client's cmd_env) plus
--- - SolutionDir, the root with a trailing backslash, when the root holds a .sln or .slnx (easy-dotnet starts Roslyn
---   in the solution's folder), as Visual Studio passes it to every project of a solution. MSBuild reads environment
---   variables as properties, and the C# and C++ defaults only set SolutionDir when it is empty. Without it, a C++
---   project importing $(SolutionDir)something fails to load, and since easy-dotnet's server 3.4 the C# projects that
---   reference it lose all their files to "Miscellaneous Files" (no errors, no K or gd).
--- - CustomAfterMicrosoftCommonTargets, M.cppcli_targets, which every project imports at the end of its targets.
---@param root? string
---@param base? table<string, string>
---@return table<string, string>
function M.roslyn_env(root, base)
  local env = vim.deepcopy(base or {})
  env.CustomAfterMicrosoftCommonTargets = (M.cppcli_targets:gsub("/", "\\"))
  if root and vim.fn.isdirectory(root) == 1 then
    for name, kind in vim.fs.dir(root) do
      if kind == "file" and (name:match("%.sln$") or name:match("%.slnx$")) then
        env.SolutionDir = (vim.fs.normalize(root):gsub("/", "\\"):gsub("\\$", "")) .. "\\"
        break
      end
    end
  end
  return env
end

--- Wraps the Roslyn client's command (vim.lsp.config[name].cmd, a list set by easy-dotnet) in a function that starts
--- it as Neovim would (cwd the root, the client's cmd_env, detached as configured) with M.roslyn_env added and
--- recorded for :LspInfo. Call it after easy-dotnet's setup, which sets the config, and before Roslyn starts. Returns
--- false, changing nothing, when the command isn't a list (already wrapped, or easy-dotnet changed its config).
---@param name? string the client's name, "easy_dotnet" by default
---@return boolean
function M.wrap_roslyn(name)
  name = name or "easy_dotnet"
  local cmd = (vim.lsp.config[name] or {}).cmd
  if type(cmd) ~= "table" then
    return false
  end
  vim.lsp.config(name, {
    cmd = function(dispatchers, config)
      local env = M.roslyn_env(config.root_dir, config.cmd_env)
      require("utils.lsp").record(name, config.root_dir, cmd, env)
      return vim.lsp.rpc.start(cmd, dispatchers, {
        cwd = config.cmd_cwd or config.root_dir,
        env = env,
        detached = config.detached,
      })
    end,
  })
  return true
end

--- Starts Roslyn for the solution chosen for Neovim's folder, before any C# file opens, attached to no buffer. Not
--- easy-dotnet's own preload: it preloads inside its setup, before M.wrap_roslyn can run, and its
--- vim.lsp.start(config) attaches the current buffer. easy-dotnet loads at VimEnter or :cd in a .NET folder
--- (lua/plugins/lsp/easy-dotnet.lua), where that is any file or the empty start buffer, and Roslyn then failed every
--- diagnostic pull for it: "Failed to get language for textDocument/diagnostic" on each BufEnter. C# buffers attach
--- through easy-dotnet's vim.lsp.enable, which reuses this client (same name and root). easy-dotnet.current_solution is
--- internal: when it is gone, nothing preloads and Roslyn starts with the first C# file instead.
---@param name? string the client's name, "easy_dotnet" by default
function M.preload_roslyn(name)
  name = name or "easy_dotnet"
  local ok, solution = pcall(function()
    return require("easy-dotnet.current_solution").try_get_selected_solution()
  end)
  local config = vim.lsp.config[name]
  if not (ok and type(solution) == "string" and config) then
    return
  end
  vim.lsp.start(vim.tbl_deep_extend("force", config, { root_dir = vim.fs.dirname(solution) }), { attach = false })
end

return M
