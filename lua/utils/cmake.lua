-- CMake presets and build folders, read from the files instead of parsing `cmake --list-presets` text. Shared by
-- utils/clangd.lua (where a build folder is), utils/overseer.lua (which presets to offer) and utils/dap.lua (which
-- executables a build makes, from CMake's file API).

---@class utils.cmake
local M = {}

local preset_files = { "CMakeUserPresets.json", "CMakePresets.json" }

--- A JSON file's content, or nil when it is missing or invalid: a broken presets file means no presets, not an
--- error on every lookup.
---@param path string
---@return any?
local function read_json(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local content = file:read("*a")
  file:close()
  local ok, data = pcall(vim.json.decode, content)
  return ok and data or nil
end

--- The nearest folder at or above `dir` with a presets file.
---@param dir string
---@return string?
function M.root(dir)
  return vim.fs.root(dir, preset_files)
end

--- All presets of one kind ("configurePresets", "buildPresets", ...), hidden ones included because others inherit
--- from them. CMakeUserPresets.json comes first and wins a name both files use.
---@param root string
---@param kind string
---@return table<string, table> by_name, string[] order names in file order
function M.presets(root, kind)
  local by_name, order = {}, {}
  for _, file in ipairs(preset_files) do
    local data = read_json(vim.fs.joinpath(root, file))
    for _, preset in ipairs(type(data) == "table" and data[kind] or {}) do
      if type(preset) == "table" and preset.name and not by_name[preset.name] then
        by_name[preset.name] = preset
        table.insert(order, preset.name)
      end
    end
  end
  return by_name, order
end

--- The first non-nil `get(preset)` along a preset's `inherits` chain, depth first, as CMake resolves fields: the
--- preset itself, then each parent in order. `seen` stops a cycle in a broken file.
---@param by_name table<string, table>
---@param name string
---@param get fun(preset: table): any
---@param seen? table<string, boolean>
---@return any
local function walk(by_name, name, get, seen)
  local preset = by_name[name]
  seen = seen or {}
  if not preset or seen[name] then
    return nil
  end
  seen[name] = true
  local value = get(preset)
  if value ~= nil then
    return value
  end
  local parents = type(preset.inherits) == "string" and { preset.inherits } or preset.inherits or {}
  for _, parent in ipairs(parents) do
    value = walk(by_name, parent, get, seen)
    if value ~= nil then
      return value
    end
  end
end

--- A preset's field, from the preset itself or else the first parent in `inherits` that has it.
---@param by_name table<string, table>
---@param name string
---@param field string
---@return any
function M.resolve(by_name, name, field)
  return walk(by_name, name, function(preset)
    return preset[field]
  end)
end

--- A cache variable's value. CMake allows both `"VAR": "value"` and `"VAR": { "type": ..., "value": ... }`.
---@param by_name table<string, table>
---@param name string
---@param var string
---@return string?
function M.cache_var(by_name, name, var)
  return walk(by_name, name, function(preset)
    local value = (preset.cacheVariables or {})[var]
    if type(value) == "table" then
      return value.value
    end
    return value
  end)
end

--- The target architecture when a configure preset must run inside vcvarsall.bat's environment, else nil.
--- Either its `architecture` or `toolset` has "strategy": "external" (CMake's way of saying the environment is set
--- up outside CMake, as Visual Studio's presets do; Waku's presets use this), or its compiler is cl or clang-cl.
---@param root string
---@param configure_preset string
---@return string?
function M.msvc_arch(root, configure_preset)
  local by_name = M.presets(root, "configurePresets")
  local function arch()
    local value = M.resolve(by_name, configure_preset, "architecture")
    return type(value) == "table" and value.value or type(value) == "string" and value or "x64"
  end
  for _, field in ipairs { "architecture", "toolset" } do
    local value = M.resolve(by_name, configure_preset, field)
    if type(value) == "table" and value.strategy == "external" then
      return arch()
    end
  end
  for _, var in ipairs { "CMAKE_CXX_COMPILER", "CMAKE_C_COMPILER" } do
    local compiler = M.cache_var(by_name, configure_preset, var)
    local name = type(compiler) == "string" and vim.fs.basename(compiler):lower():gsub("%.exe$", "")
    if name == "cl" or name == "clang-cl" then
      return arch()
    end
  end
  return nil
end

--- The configure preset a build preset builds.
---@param root string
---@param build_preset string
---@return string?
function M.build_configure_preset(root, build_preset)
  return M.resolve(M.presets(root, "buildPresets"), build_preset, "configurePreset")
end

--- Names of the presets of one kind that can be run: hidden ones left out.
---@param root string
---@param kind string
---@return string[]
function M.names(root, kind)
  local by_name, order = M.presets(root, kind)
  return vim.tbl_filter(function(name)
    return not by_name[name].hidden
  end, order)
end

--- Expands the CMake preset macros a binaryDir uses. ${presetName} is the preset being configured, even when the
--- binaryDir comes from a parent.
---@param dir string
---@param root string
---@param preset_name string
---@return string
local function expand(dir, root, preset_name)
  local macros = {
    sourceDir = root,
    sourceParentDir = vim.fs.dirname(root),
    sourceDirName = vim.fs.basename(root),
    presetName = preset_name,
  }
  dir = dir:gsub("%${(%w+)}", function(name)
    return macros[name]
  end)
  dir = dir:gsub("%$env{([%w_]+)}", function(name)
    return vim.env[name] or ""
  end)
  if not vim.fs.normalize(dir):match("^%a:/") and not vim.startswith(dir, "/") then
    dir = vim.fs.joinpath(root, dir)
  end
  return vim.fs.normalize(dir)
end

--- A configure preset's build folder: the first binaryDir along its `inherits` chain, macros expanded.
---@param root string
---@param name string configure preset
---@param by_name? table<string, table> configure presets, when the caller already read them
---@return string?
function M.binary_dir(root, name, by_name)
  local dir = M.resolve(by_name or M.presets(root, "configurePresets"), name, "binaryDir")
  return type(dir) == "string" and expand(dir, root, name) or nil
end

-- CMake's file API: a query file in a build folder makes every configure of it write a reply describing the build,
-- including each target and its output files. https://cmake.org/cmake/help/latest/manual/cmake-file-api.7.html
local api_client = "client-nvim"

--- Asks for the codemodel reply. The query must exist before CMake configures, so the configure tasks call this.
---@param build_dir string
function M.query_codemodel(build_dir)
  local dir = vim.fs.joinpath(build_dir, ".cmake", "api", "v1", "query", api_client)
  local file = vim.fs.joinpath(dir, "codemodel-v2")
  if not vim.uv.fs_stat(file) then
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile({}, file)
  end
end

-- Multi-config builds (Visual Studio, Ninja Multi-Config) report every configuration: these are the ones to debug.
M.debug_configs = { "Debug", "RelWithDebInfo" }

---@class utils.cmake.Executable
---@field name string target name
---@field path string the executable, absolute
---@field config string configuration name; "" in a single-config build without CMAKE_BUILD_TYPE
---@field multi_config boolean the build has several configurations, so building needs --config

--- The executable targets in the newest file API reply of `build_dir`. nil when there is no reply: the folder was
--- never configured, or not since the query was written.
---@param build_dir string
---@return utils.cmake.Executable[]?
function M.executables(build_dir)
  local reply = vim.fs.joinpath(build_dir, ".cmake", "api", "v1", "reply")
  local indexes = vim.fn.glob(vim.fs.joinpath(reply, "index-*.json"), false, true)
  if #indexes == 0 then
    return nil
  end
  -- CMake's documented rule: the index file whose name sorts last is the newest.
  table.sort(indexes)
  local entry = vim.tbl_get(read_json(indexes[#indexes]) or {}, "reply", api_client, "codemodel-v2")
  local codemodel = entry and entry.jsonFile and read_json(vim.fs.joinpath(reply, entry.jsonFile))
  if not codemodel then
    return nil
  end

  local configs = codemodel.configurations or {}
  local multi = #configs > 1
  local found = {}
  for _, config in ipairs(configs) do
    if not multi or vim.list_contains(M.debug_configs, config.name) then
      for _, ref in ipairs(config.targets or {}) do
        local target = read_json(vim.fs.joinpath(reply, ref.jsonFile))
        if target and target.type == "EXECUTABLE" then
          -- Artifacts also list the .pdb next to the .exe. Paths are relative to the build folder unless the output
          -- goes outside it.
          local paths = vim.tbl_map(function(a)
            return a.path
          end, target.artifacts or {})
          local exe = vim.iter(paths):find(function(p)
            return p:lower():match("%.exe$") ~= nil
          end) or paths[1]
          if exe then
            exe = vim.fs.normalize(exe)
            if not exe:match("^%a:/") and not vim.startswith(exe, "/") then
              exe = vim.fs.joinpath(vim.fs.normalize(build_dir), exe)
            end
            table.insert(found, { name = target.name, path = exe, config = config.name or "", multi_config = multi })
          end
        end
      end
    end
  end
  return found
end

return M
