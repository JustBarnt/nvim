-- compile_commands.json for Visual Studio C++ projects (.vcxproj), so clangd works on them. Visual Studio's IntelliSense
-- gets each file's compiler flags from an MSBuild target, GetClCommandLines (Microsoft.Cpp.DesignTime.targets), and
-- MSBuild 17.8+ prints a target's items as JSON with -getItem: the exact command lines, about a second per project,
-- without building. Each command becomes one compile_commands.json entry per source file.
-- Plan and tests behind it: https://claude.ai/artifact/VHqWGa7bcLc2vXrKHQr3EH
--
-- Limit, as in Visual Studio: headers a project generates while it builds (custom build steps, MIDL, Qt's moc) exist
-- only after one build; the command says which projects have such steps.

---@class utils.vcxproj
local M = {}

-- Item types that generate files during a build, listed per project so the command can say that it needs one build.
M.generator_items = { "CustomBuild", "Midl", "QtMoc", "QtUic", "QtRcc" }

-- Sources clangd can compile; ClCommandLines also holds HLSL (FxCompile) groups.
local SOURCE_EXT = { c = true, cc = true, cpp = true, cxx = true, ["c++"] = true }

-- The configuration chosen per solution: by its path, and by its file name for the same solution checked out elsewhere.
M.store_file = vim.fs.joinpath(vim.fn.stdpath("state"), "vcxproj-configurations.json")

--- A path as a lookup key: normalized and lower case, because Windows paths ignore case and the same solution reaches
--- here spelled as typed, as found, or as MSBuild prints it.
---@param path string
---@return string
local function key(path)
  return vim.fs.normalize(path):lower()
end

--- A file's text without its byte order mark, nil when it can't be opened. Binary mode: a solution's CRLF line ends
--- reach the line patterns as they are.
---@param path string
---@return string?
local function read(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  -- A UTF-8 byte order mark, which Visual Studio writes.
  return (text:gsub("^\239\187\191", ""))
end

--- The .vcxproj files of a solution (.sln or .slnx), or the project itself. Absolute, normalized paths, in the order
--- the solution's tree shows them (lua/utils/solution.lua).
---@param path string
---@return string[]
function M.projects(path)
  path = vim.fs.normalize(path)
  if path:lower():match("%.vcxproj$") then
    return { path }
  end
  local found = {}
  for _, project in ipairs(require("utils.solution").projects(path)) do
    if project.type == "cpp" then
      table.insert(found, project.path)
    end
  end
  return found
end

--- The Configuration|Platform pairs the projects declare (ProjectConfiguration items), in their order, without repeats.
---@param projects string[]
---@return string[]
function M.configurations(projects)
  local seen, out = {}, {}
  for _, project in ipairs(projects) do
    for config in (read(project) or ""):gmatch('<ProjectConfiguration%s+Include="([^"]+)"') do
      if not seen[config] then
        seen[config] = true
        table.insert(out, config)
      end
    end
  end
  return out
end

--- The Configuration|Platform pairs to build a solution with, which MSBuild takes from the solution, not its projects
--- (a solution's Debug|x86 builds the projects' Debug|Win32). From a .sln's SolutionConfigurationPlatforms, a .slnx's
--- BuildType and Platform names, or a .vcxproj's own ProjectConfiguration items.
---@param path string
---@return string[]
function M.solution_configurations(path)
  local lower = path:lower()
  if lower:match("%.vcxproj$") then
    return M.configurations { path }
  end
  local text = read(path) or ""
  local out = {}
  if lower:match("%.slnx$") then
    local types, platforms = {}, {}
    for name in text:gmatch('<BuildType%s+Name="([^"]+)"') do
      table.insert(types, name)
    end
    for name in text:gmatch('<Platform%s+Name="([^"]+)"') do
      table.insert(platforms, name)
    end
    for _, t in ipairs(types) do
      for _, p in ipairs(platforms) do
        table.insert(out, t .. "|" .. p)
      end
    end
    return out
  end
  local section = text:match("GlobalSection%(SolutionConfigurationPlatforms%)[^\n]*\n(.-)EndGlobalSection")
  for config in (section or ""):gmatch("([^\r\n=]-|[^\r\n=]-)%s*=") do
    table.insert(out, vim.trim(config))
  end
  return out
end

--- The solution configuration that builds a project configuration, the kind :VcxprojDatabase remembers: Visual
--- Studio's C++ solutions call a configuration Debug|x86 when their projects build Debug|Win32, so the names can't
--- just be compared. Found by, in order:
---   1. a .sln's ProjectConfigurationPlatforms line `{guid}.Debug|x86.ActiveCfg = Debug|Win32` (the first project
---      that maps to it decides), a .slnx's x86 for a project's Win32 (its default mapping; per-project <Platform>
---      overrides aren't read), or a .vcxproj's own configuration
---   2. a solution configuration of the same name
--- nil when none of the solution's configurations builds it.
---@param path string .sln, .slnx or .vcxproj
---@param project_config string Configuration|Platform
---@return string?
function M.solution_configuration(path, project_config)
  local available = M.solution_configurations(path)
  local wanted = project_config:lower()
  local function listed(config)
    for _, c in ipairs(available) do
      if c:lower() == config:lower() then
        return c
      end
    end
  end
  local lower = path:lower()
  if lower:match("%.sln$") then
    local section = (read(path) or ""):match(
      "GlobalSection%(ProjectConfigurationPlatforms%)[^\n]*\n(.-)EndGlobalSection"
    )
    for line in (section or ""):gmatch("[^\r\n]+") do
      local solution_config, built = line:match("}%.(.+)%.ActiveCfg%s*=%s*(.-)%s*$")
      local found = built and built:lower() == wanted and listed(solution_config)
      if found then
        return found
      end
    end
  elseif lower:match("%.slnx$") then
    local configuration, platform = project_config:match("^(.-)|(.+)$")
    if platform and platform:lower() == "win32" then
      local found = listed(configuration .. "|x86")
      if found then
        return found
      end
    end
  end
  return listed(project_config)
end

--- Whether a project declares a configuration.
---@param project string
---@param config string
---@return boolean
function M.has_configuration(project, config)
  return (read(project) or ""):find('<ProjectConfiguration%s+Include="' .. vim.pesc(config) .. '"') ~= nil
end

--- The remembered configurations, always with both tables: a missing or damaged file reads as empty, so it costs the
--- remembered choices (asked again), never the command.
---@return table
local function read_store()
  local ok, data = pcall(vim.json.decode, read(M.store_file) or "{}")
  data = ok and type(data) == "table" and data or {}
  data.by_path = type(data.by_path) == "table" and data.by_path or {}
  data.by_name = type(data.by_name) == "table" and data.by_name or {}
  return data
end

-- The store as last read, and the file it came from. The statusline asks for the remembered configuration on every
-- redraw, so the file is read once and again only after M.remember writes it (or M.store_file points elsewhere, as
-- in the tests). A choice made in another Neovim shows here after a restart.
---@type { file: string, data: table }?
local store_cache

-- Per buffer: the solution found for it, under the buffer's name when it was looked up (false: none). A renamed
-- buffer is looked up again; M.remember clears it all.
---@type table<integer, { name: string, solution: string|false }>
local solution_cache = {}

--- The store, read once and kept until M.remember changes it.
---@return table
local function cached_store()
  if not store_cache or store_cache.file ~= M.store_file then
    store_cache = { file = M.store_file, data = read_store() }
  end
  return store_cache.data
end

--- The configuration remembered for a solution: by its path, else by its file name.
---@param solution string
---@return string?
function M.remembered(solution)
  local store = cached_store()
  return store.by_path[key(solution)] or store.by_name[vim.fs.basename(solution):lower()]
end

--- Remembers the Configuration|Platform picked for a solution, twice: by its path, and by its file name, so a second
--- checkout of the same solution elsewhere (a worktree, home and work) starts from the same choice (Brent's call in
--- the qmlls/vcxproj doc).
---@param solution string
---@param config string
function M.remember(solution, config)
  local store = read_store()
  store.by_path[key(solution)] = config
  store.by_name[vim.fs.basename(solution):lower()] = config
  vim.fn.mkdir(vim.fs.dirname(M.store_file), "p")
  vim.fn.writefile({ vim.json.encode(store) }, M.store_file)
  store_cache = { file = M.store_file, data = store }
  -- A buffer looked up before this choice may now have a solution to show.
  solution_cache = {}
end

--- The solution whose database a buffer's clangd uses: the database saved for the buffer's clangd root
--- (lua/utils/clangd.lua), and the solution its vcxproj.json names. A library with its own solution inside a solution
--- that builds it shares the outer root, so this is the outer solution, not the nearest one. nil when that database
--- didn't come from this command.
---@param buf integer
---@return string?
local function database_solution(buf)
  -- require, not Utils: the tests load this module bare.
  local clangd = require("utils.clangd")
  local root = clangd.root(buf)
  local dir = root and clangd.saved(root)
  if not dir then
    return nil
  end
  local ok, meta = pcall(vim.json.decode, read(vim.fs.joinpath(dir, "vcxproj.json")) or "")
  if ok and type(meta) == "table" and type(meta.solution) == "string" and vim.uv.fs_stat(meta.solution) then
    return vim.fs.normalize(meta.solution)
  end
end

--- The solution or project a buffer belongs to, for the statusline: the solution of the database its clangd uses,
--- else the first of M.find's candidates that has a remembered configuration, else the only candidate. The upward
--- search runs once per buffer, not per redraw.
---@param buf integer
---@return string?
function M.solution_for(buf)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  local name = vim.api.nvim_buf_get_name(buf)
  local cached = solution_cache[buf]
  if not cached or cached.name ~= name then
    local found = name ~= "" and database_solution(buf) or false
    if not found then
      local candidates = name ~= "" and M.find(vim.fs.dirname(vim.fs.normalize(name))) or {}
      found = #candidates == 1 and candidates[1] or false
      for _, candidate in ipairs(candidates) do
        if M.remembered(candidate) then
          found = candidate
          break
        end
      end
    end
    cached = { name = name, solution = found }
    solution_cache[buf] = cached
  end
  return cached.solution or nil
end

--- The statusline's text for a C or C++ buffer: the Configuration|Platform its solution's database was built with,
--- or nil when there is no solution or no configuration picked yet.
---@param buf integer
---@return string?
function M.status(buf)
  local solution = M.solution_for(buf)
  return solution and M.remembered(solution) or nil
end

--- The statusline's click on the configuration: picks another one for the current buffer's solution and rebuilds
--- the database, as :VcxprojDatabase! does. Called by the statusline with (minwid, clicks, button, mods).
function M.click()
  local solution = M.solution_for(0)
  M.command(solution or "", true)
end

--- Where a solution's compile_commands.json goes: Neovim's cache folder, one folder per solution path.
---@param solution string
---@return string
function M.database_dir(solution)
  local name = vim.fs.basename(solution):gsub("%.%w+$", "")
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "vcxproj", name .. "-" .. vim.fn.sha256(key(solution)):sub(1, 10))
end

--- A project's target as cl.exe's bin folder names it: x86 (MSBuild's Win32), x64 or arm64. Default x64.
---@param props table<string, string> MSBuild property PlatformTarget
---@return string
local function target_arch(props)
  local target = (props.PlatformTarget or "x64"):lower()
  return target == "win32" and "x86" or target
end

--- cl.exe for a project, as Visual Studio runs it: <VCToolsInstallDir>bin/Hostx64/<target>/cl.exe. The path names
--- the install and toolset, from which lua/utils/clangd.lua sets up MSVC's environment and picks the matching clangd.
---@param props table<string, string> MSBuild properties VCToolsInstallDir and PlatformTarget
---@return string
function M.compiler(props)
  local tools = props.VCToolsInstallDir or ""
  if tools == "" then
    return "cl.exe"
  end
  return vim.fs.normalize(vim.fs.joinpath(tools, "bin", "Hostx64", target_arch(props), "cl.exe"))
end

-- Files a build step writes that a compile reads.
local CODE_EXT = { h = true, hh = true, hpp = true, hxx = true, inl = true, ipp = true, tlh = true, tli = true }
for ext in pairs(SOURCE_EXT) do
  CODE_EXT[ext] = true
end

--- Whether a build step's Outputs (;-separated) include a header or a source file.
---@param outputs string?
---@return boolean
local function generates_code(outputs)
  for file in (outputs or ""):gmatch("[^;]+") do
    local ext = file:match("%.([^.\\/]+)%s*$")
    if ext and CODE_EXT[ext:lower()] then
      return true
    end
  end
  return false
end

---@class utils.vcxproj.Result
---@field entries table[] compile_commands.json entries
---@field generators table<string, integer> generator item type to its count

--- The project's intermediate folder, absolute and without a trailing slash: MSBuild's IntDir, which is relative to the
--- project's folder (ProjectDir) unless it starts with a drive or `\\`. nil when MSBuild reported none.
---@param props table<string, string> MSBuild properties IntDir and ProjectDir
---@return string?
function M.int_dir(props)
  local dir = vim.trim(props.IntDir or "")
  if dir == "" then
    return nil
  end
  if not (dir:match("^%a:") or dir:match("^[\\/][\\/]")) then
    local project = vim.trim(props.ProjectDir or "")
    if project == "" then
      return nil
    end
    dir = project:gsub("[\\/]+$", "") .. "\\" .. dir
  end
  -- No trailing backslash: in `/I"dir\"` it would escape the closing quote.
  return (dir:gsub("[\\/]+$", ""))
end

--- Converts MSBuild's -getItem/-getProperty JSON for one project into compile_commands.json entries. IncludePath
--- (Visual Studio's "VC++ Directories": MSVC, the Windows SDK and a project's own additions) isn't on the command
--- line, so it's added, as system headers (/imsvc: no warnings from them). The intermediate folder (M.int_dir) is
--- added as an include folder too: cl.exe's `#import "x.dll"` writes x.tlh and x.tli there, and clang, which can't
--- read a type library, can `#include "x.tlh"` from the last build instead.
---@param json table decoded MSBuild output: { Properties = {...}, Items = { ClCommandLines = {...}, ... } }
---@return utils.vcxproj.Result
function M.convert(json)
  local props = json.Properties or {}
  local items = json.Items or {}
  local compiler = M.compiler(props)
  -- clang picks its target from its own default (x86_64), not from cl.exe's folder: without -m32 a Win32 project is
  -- parsed as 64-bit (_WIN64 defined, 8-byte size_t and pointers), and code written for 32-bit fails to parse.
  -- __clang_analyzer__: cl.exe builds the project, but clang parses it, so clang-cl's _MSC_VER with __clang__ reaches
  -- headers that refuse that pair. CryptoPP's config_os.h stops with `#error "Unsupported configuration"` unless
  -- __clang_analyzer__ is defined. Not -U__clang__: MSVC's own STL then calls cl-only builtins clang lacks. The real
  -- build never sees this flag.
  local head = '"' .. compiler .. '"' .. (target_arch(props) == "x86" and " -m32" or "") .. " -D__clang_analyzer__"
  local system = {}
  for dir in (props.IncludePath or ""):gmatch("[^;]+") do
    if vim.trim(dir) ~= "" then
      table.insert(system, '/imsvc"' .. vim.trim(dir):gsub("\\$", "") .. '"')
    end
  end
  -- The intermediate folder goes after the project's own /I folders and before the system ones: only files the build
  -- generated are found there.
  local int_dir = M.int_dir(props)
  local folders = table.concat(system, " ")
  if int_dir then
    folders = '/I"' .. int_dir .. '" ' .. folders
  end
  local entries = {}
  for _, group in ipairs(items.ClCommandLines or {}) do
    for file in (group.Files or ""):gmatch("[^;]+") do
      local ext = file:match("%.([^.\\/]+)$")
      if ext and SOURCE_EXT[ext:lower()] then
        table.insert(entries, {
          directory = group.WorkingDirectory,
          file = file,
          command = table.concat({ head, group.Identity, folders, '"' .. file .. '"' }, " "),
        })
      end
    end
  end
  local generators = {}
  for _, name in ipairs(M.generator_items) do
    local n = 0
    for _, item in ipairs(type(items[name]) == "table" and items[name] or {}) do
      -- A custom build step counts only when it writes code: CMake's projects each have one that reruns CMake and
      -- writes a .stamp file. MIDL and Qt's steps always write headers or sources.
      if name ~= "CustomBuild" or generates_code(item.Outputs) then
        n = n + 1
      end
    end
    if n > 0 then
      generators[name] = n
    end
  end
  return { entries = entries, generators = generators }
end

---@type string|false|nil
local msbuild_path

--- MSBuild.exe from the newest Visual Studio (vswhere; cached).
---@return string?
function M.msbuild()
  if msbuild_path == nil then
    msbuild_path = false
    local ok, proc = pcall(vim.system, {
      require("utils.msvc").vswhere(),
      "-latest",
      "-prerelease",
      "-products",
      "*",
      "-requires",
      "Microsoft.Component.MSBuild",
      "-find",
      "MSBuild\\**\\Bin\\amd64\\MSBuild.exe",
    }, { text = true })
    local result = ok and proc:wait() or nil
    local path = result and result.code == 0 and vim.split(vim.trim(result.stdout or ""), "\n")[1] or ""
    msbuild_path = path ~= "" and vim.fs.normalize(vim.trim(path)) or false
  end
  return msbuild_path or nil
end

--- The MSBuild command that asks one project of `solution` for its command lines. It sets the Solution* properties
--- Visual Studio sets when it builds through a solution: MSBuild run on a lone .vcxproj leaves them unset, and a
--- project that imports `$(SolutionDir)...` then finds nothing, since SolutionDir falls back to its own folder.
---@param msbuild string
---@param project string
---@param solution string
---@param config string Configuration|Platform
---@return string[]
function M.msbuild_command(msbuild, project, solution, config)
  local configuration, platform = config:match("^(.-)|(.+)$")
  -- Windows paths, as Visual Studio passes them; SolutionDir ends in \ because projects write $(SolutionDir)name.
  local path = vim.fs.normalize(solution):gsub("/", "\\")
  local file = vim.fs.basename(path)
  local cmd = {
    msbuild,
    project,
    "-nologo",
    "-t:GetClCommandLines",
    "-p:Configuration=" .. configuration,
    "-p:Platform=" .. platform,
    "-p:SolutionDir=" .. vim.fs.dirname(vim.fs.normalize(solution)):gsub("/", "\\") .. "\\",
    "-p:SolutionPath=" .. path,
    "-p:SolutionName=" .. vim.fn.fnamemodify(file, ":r"),
    "-p:SolutionFileName=" .. file,
    "-p:SolutionExt=." .. vim.fn.fnamemodify(file, ":e"),
    "-getProperty:IncludePath",
    "-getProperty:VCToolsInstallDir",
    "-getProperty:PlatformTarget",
    "-getProperty:IntDir",
    "-getProperty:ProjectDir",
    "-getItem:ClCommandLines",
  }
  for _, name in ipairs(M.generator_items) do
    table.insert(cmd, "-getItem:" .. name)
  end
  return cmd
end

--- Asks MSBuild for one project's command lines, in the background.
---@param msbuild string
---@param project string
---@param solution string the solution the project is built through
---@param config string Configuration|Platform
---@param on_done fun(result?: utils.vcxproj.Result, err?: string)
function M.query(msbuild, project, solution, config, on_done)
  vim.system(M.msbuild_command(msbuild, project, solution, config), { text = true }, function(result)
    local ok, json = pcall(vim.json.decode, result.stdout or "")
    if result.code ~= 0 or not ok or type(json) ~= "table" then
      -- On failure MSBuild prints its errors, not JSON: the first error line says why.
      local why = (result.stdout or ""):match("[^\r\n]*error[^\r\n]*") or vim.trim(result.stderr or "")
      on_done(nil, why ~= "" and why or ("exit code " .. result.code))
      return
    end
    on_done(M.convert(json))
  end)
end

--- The solutions (.slnx, .sln) in the nearest folder above `dir` that has one, else the .vcxproj files there.
---@param dir string
---@return string[] candidates in the nearest folder that has any
function M.find(dir)
  for _, kind in ipairs { "%.slnx?$", "%.vcxproj$" } do
    local found = vim.fs.find(function(name)
      return name:lower():match(kind) ~= nil
    end, { path = dir, upward = true, limit = math.huge })
    if #found > 0 then
      local nearest = vim.fs.dirname(found[1])
      return vim.tbl_filter(function(path)
        return vim.fs.dirname(path) == nearest
      end, vim.tbl_map(vim.fs.normalize, found))
    end
  end
  return {}
end

--- Writes the database for a solution and Configuration|Platform: every project queried at once, entries merged (a
--- file in two projects keeps the first). Hands the folder to clangd for the solution's root.
---@param solution string
---@param config string
function M.generate(solution, config)
  local msbuild = M.msbuild()
  if not msbuild then
    vim.notify("VcxprojDatabase: no Visual Studio with MSBuild found (vswhere)", vim.log.levels.ERROR)
    return
  end
  local projects = vim.tbl_filter(function(project)
    return M.has_configuration(project, config)
  end, M.projects(solution))
  if #projects == 0 then
    vim.notify("VcxprojDatabase: no project in " .. solution .. " has " .. config, vim.log.levels.WARN)
    return
  end
  vim.notify(("VcxprojDatabase: asking MSBuild about %d project(s), %s"):format(#projects, config))
  local pending, results, notes = #projects, {}, {}
  for i, project in ipairs(projects) do
    M.query(msbuild, project, solution, config, function(result, err)
      vim.schedule(function()
        results[i] = result or { entries = {}, generators = {} }
        local name = vim.fs.basename(project)
        if err then
          table.insert(notes, name .. ": MSBuild failed: " .. err)
        elseif next(result.generators) then
          local parts = {}
          for kind, n in pairs(result.generators) do
            table.insert(parts, n .. " " .. kind)
          end
          table.sort(parts)
          table.insert(
            notes,
            ("%s generates files while it builds (%s): build it once"):format(name, table.concat(parts, ", "))
          )
        end
        pending = pending - 1
        if pending == 0 then
          M.finish(solution, config, results, notes)
        end
      end)
    end)
  end
end

--- Once every project's query is back: merges their entries (a file in two projects keeps the first, as clangd takes
--- one command per file), writes compile_commands.json and vcxproj.json (the projects it came from, for M.stale), says
--- what happened, and hands the folder to clangd for the solution's root so it restarts on it at once.
---@param solution string
---@param config string
---@param results utils.vcxproj.Result[]
---@param notes string[]
function M.finish(solution, config, results, notes)
  local entries, seen = {}, {}
  for _, result in ipairs(results) do
    for _, entry in ipairs(result.entries) do
      if not seen[key(entry.file)] then
        seen[key(entry.file)] = true
        table.insert(entries, entry)
      end
    end
  end
  local dir = M.database_dir(solution)
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ vim.json.encode(entries) }, vim.fs.joinpath(dir, "compile_commands.json"))
  -- What the database came from, for the "projects changed since" notice (stale).
  vim.fn.writefile(
    { vim.json.encode { solution = solution, config = config, projects = M.projects(solution) } },
    vim.fs.joinpath(dir, "vcxproj.json")
  )
  local summary = ("VcxprojDatabase: %d files from %s (%s)"):format(#entries, vim.fs.basename(solution), config)
  vim.notify(
    table.concat(vim.list_extend({ summary }, notes), "\n"),
    #notes > 0 and vim.log.levels.WARN or vim.log.levels.INFO
  )
  if #entries > 0 then
    -- A buffer looked up before this database existed may now belong to it (solution_for).
    solution_cache = {}
    Utils.clangd.use(M.root(solution), dir)
  end
end

--- The clangd root a solution's files get: their root marker, as after/lsp/clangd.lua's root_dir finds it, else the
--- solution's folder (that root_dir's fallback).
---@param solution string
---@return string
function M.root(solution)
  local dir = vim.fs.dirname(vim.fs.normalize(solution))
  -- A file path in `dir`: vim.fs.root starts at a path's folder, so the search includes `dir` itself, as it does for
  -- a buffer in it.
  -- clangd's own list, so the two roots can't drift apart. require, not Utils: the tests load this module bare.
  return vim.fs.root(dir .. "/x", require("utils.clangd").root_markers) or dir
end

--- Projects changed since the database in `dir` was written, when it came from this command.
---@param dir string
---@return string[]
function M.stale(dir)
  local ok, meta = pcall(vim.json.decode, read(vim.fs.joinpath(dir, "vcxproj.json")) or "")
  local db = vim.uv.fs_stat(vim.fs.joinpath(dir, "compile_commands.json"))
  if not ok or type(meta) ~= "table" or not db then
    return {}
  end
  local changed = {}
  for _, project in ipairs(meta.projects or {}) do
    local stat = vim.uv.fs_stat(project)
    if stat and stat.mtime.sec > db.mtime.sec then
      table.insert(changed, vim.fs.basename(project))
    end
  end
  return changed
end

--- :VcxprojDatabase[!] [solution or project]: the nearest one when none is given. The configuration is asked once per
--- solution and remembered; ! asks again.
---@param arg string
---@param ask boolean
function M.command(arg, ask)
  local function with_solution(solution)
    local remembered = not ask and M.remembered(solution)
    if remembered then
      return M.generate(solution, remembered)
    end
    local configs = M.configurations(M.projects(solution))
    if #configs == 0 then
      vim.notify("VcxprojDatabase: no C++ projects with configurations in " .. solution, vim.log.levels.WARN)
      return
    end
    vim.ui.select(configs, { prompt = "Configuration for " .. vim.fs.basename(solution) }, function(config)
      if config then
        M.remember(solution, config)
        -- The statusline shows the configuration; nothing else redraws it until the next cursor move.
        vim.cmd.redrawstatus()
        M.generate(solution, config)
      end
    end)
  end
  if arg ~= "" then
    return with_solution(vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(arg), ":p")))
  end
  -- The solution whose database this buffer's clangd already uses, so a library inside a bigger solution rebuilds the
  -- bigger one's database rather than starting a second one. An explicit argument still picks any solution.
  local current = vim.api.nvim_buf_get_name(0) ~= "" and database_solution(0)
  if current then
    return with_solution(current)
  end
  local dir = vim.fn.expand("%:p:h")
  local candidates = M.find(dir ~= "" and dir or vim.fn.getcwd())
  if #candidates == 0 then
    vim.notify("VcxprojDatabase: no .slnx, .sln or .vcxproj above this file", vim.log.levels.WARN)
  elseif #candidates == 1 then
    with_solution(candidates[1])
  else
    vim.ui.select(candidates, { prompt = "Solution", format_item = vim.fs.basename }, function(choice)
      if choice then
        with_solution(choice)
      end
    end)
  end
end

--- :VcxprojDatabase and <leader>cV. Terminal only (init.lua calls it outside VSNeo): Visual Studio has its own
--- IntelliSense, and VSNeo runs no clangd.
function M.setup()
  vim.api.nvim_create_user_command("VcxprojDatabase", function(opts)
    M.command(vim.trim(opts.args), opts.bang)
  end, {
    nargs = "?",
    bang = true,
    complete = "file",
    desc = "compile_commands.json for clangd from a Visual Studio solution or .vcxproj (! asks the configuration again)",
  })
  -- Next to <leader>cD (:ClangdDatabase), the other way to give clangd its database.
  vim.keymap.set("n", "<leader>cV", "<CMD>VcxprojDatabase<CR>", {
    desc = "compile_commands.json from the Visual Studio solution",
  })
end

return M
