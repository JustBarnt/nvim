-- CMake presets, read from the files instead of parsing `cmake --list-presets` text. Shared by utils/clangd.lua
-- (where a build folder is) and utils/overseer.lua (which presets to offer).

---@class utils.cmake
local M = {}

local preset_files = { "CMakeUserPresets.json", "CMakePresets.json" }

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

return M
