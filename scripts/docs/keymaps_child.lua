-- Runs inside the child Neovim that scripts/docs/keymaps.lua starts: loads the config as one host and writes the
-- global mappings it set to a JSON file.
--   nvim --headless -u NONE -l scripts/docs/keymaps_child.lua <root> <terminal|vsneo> <output.json>
-- The file holds { rows, errors }. Rows are { mode, lhs, desc, file, line? }, with file relative to the root. `line`
-- is absent for a key a plugin spec declares: lazy.nvim sets it, so the code that sets it is not in this config.

local root, host, out = vim.fs.normalize(_G.arg[1]), _G.arg[2], _G.arg[3]

-- Same start as tests/helpers.lua: the repo on the runtimepath, g:vsneo set before init.lua runs.
vim.opt.rtp:prepend(root)
-- -u NONE leaves this off, and lazy.nvim does nothing without it.
vim.go.loadplugins = true
if host == "vsneo" then
  vim.g.vsneo = 1
  -- The vsneo API and these commands exist only inside VSNeo. Stubbed as tests/helpers.lua does, so a config that
  -- calls them while it starts loads here too.
  _G.vsneo = setmetatable({}, {
    __index = function()
      return function() end
    end,
  })
  vim.api.nvim_create_user_command("Sethandler", function() end, { nargs = "*" })
  vim.api.nvim_create_user_command("Vsc", function() end, { nargs = "*" })
end

---@type string[]
local errors = {}

---@type { mode: string, lhs: string, desc: string?, file: string, line: integer }[]
local recorded = {}
local set = vim.keymap.set
local prefix = root .. "/"

---@param source string a frame's `source`, "@path" for a file
---@return string? file relative to the root, nil for code outside the config
local function relative(source)
  if source:sub(1, 1) ~= "@" then
    return nil
  end
  local path = vim.fs.normalize(source:sub(2))
  if path:sub(1, #prefix):lower() ~= prefix:lower() then
    return nil
  end
  local rel = path:sub(#prefix + 1)
  -- The tests' data folder is inside the repo and holds lazy.nvim, which sets the keys that plugin specs declare.
  return not rel:match("^%.tests/") and rel or nil
end

--- Where a mapping is set. Usually the line of the vim.keymap.set call. When a local helper in a file makes the
--- call and that file's own top level calls the helper (`vsc(...)` in keymaps_vsneo.lua), the helper's line would be
--- the same for every key, so the line that calls the helper is used.
---@return string? file, integer? line
local function where()
  local call = debug.getinfo(3, "Sl")
  if not call then
    return nil
  end
  local caller = debug.getinfo(4, "Sl")
  if caller and caller.what == "main" and caller.source == call.source and call.what ~= "main" then
    call = caller
  end
  return relative(call.source), call.currentline
end

---@diagnostic disable-next-line: duplicate-set-field
vim.keymap.set = function(mode, lhs, rhs, opts)
  if not (opts and opts.buffer) then
    local file, line = where()
    if file then
      for _, m in ipairs(type(mode) == "table" and mode or { mode }) do
        table.insert(recorded, { mode = m, lhs = lhs, desc = opts and opts.desc, file = file, line = line })
      end
    end
  end
  return set(mode, lhs, rhs, opts)
end

dofile(root .. "/init.lua")
vim.keymap.set = set

-- Rows by mode and key; a key set twice shows the later one, as it works. Spec keys go first so that a mapping
-- set in code over one wins.
local rows = {} ---@type table<string, table>
local function add(row)
  rows[row.mode .. "\0" .. row.lhs] = row
end

--- The file under lua/plugins/ that declares each plugin's `keys`, by plugin name. lazy.nvim doesn't keep where a
--- spec came from, so the spec files are loaded once more: they only return tables. lazy.nvim merges the keys of
--- every spec of a plugin, so when two files give one plugin keys, which file set which key is lost: that is an
--- error, not a guess.
---@return table<string, string>
local function spec_files()
  local found = {} ---@type table<string, string[]>
  local function walk(spec, file)
    if type(spec) ~= "table" then
      return
    end
    if type(spec[1]) == "string" and spec.keys ~= nil then
      local name = spec.name or spec[1]:match("([^/]+)$"):gsub("%.git$", "")
      found[name] = found[name] or {}
      if not vim.tbl_contains(found[name], file) then
        table.insert(found[name], file)
      end
    end
    for _, child in ipairs(spec) do
      walk(child, file)
    end
    walk(spec.dependencies, file)
  end
  for name, kind in vim.fs.dir(root .. "/lua/plugins", { depth = math.huge }) do
    if kind == "file" and name:match("%.lua$") then
      local file = "lua/plugins/" .. name
      local loaded, spec = pcall(dofile, root .. "/" .. file)
      if loaded then
        walk(spec, file)
      end
    end
  end
  local files = {}
  for name, list in pairs(found) do
    if #list == 1 then
      files[name] = list[1]
    else
      table.sort(list)
      table.insert(
        errors,
        ("keymaps: %s declares keys in %s; give them in one file, so the cheat sheet can say where each is set"):format(
          name,
          table.concat(list, " and ")
        )
      )
    end
  end
  return files
end

local ok, lazy = pcall(require, "lazy")
if ok then
  local files = spec_files()
  for _, plugin in ipairs(lazy.plugins()) do
    -- plugin._ is lazy.nvim's internal state (no public API has a plugin's cond result or its parsed keys), so a
    -- lazy.nvim update can break these two lines first. Not the keys of a plugin that does not load here (VSNeo's
    -- cond), nor filetype keys, which are buffer-local.
    if files[plugin.name] and plugin._.cond ~= false then
      for _, key in pairs(plugin._.handlers and plugin._.handlers.keys or {}) do
        if not key.ft and key.rhs ~= false then
          add { mode = key.mode or "n", lhs = key.lhs, desc = key.desc, file = files[plugin.name] }
        end
      end
    end
  end
end
for _, row in ipairs(recorded) do
  add(row)
end

-- Only what exists now: a key removed later (VSNeo's gi and gr) or never set is not documented.
local result = {}
for _, row in pairs(rows) do
  local map = vim.fn.maparg(row.lhs, row.mode, false, true)
  if map.lhs ~= nil and (map.buffer or 0) == 0 then
    table.insert(result, row)
  end
end
vim.fn.writefile({ vim.json.encode { rows = result, errors = errors } }, out)
