-- Executable lookups remembered across sessions, for checks that run at every start. On Windows vim.fn.executable
-- searches every PATH folder for every PATHEXT extension and caches nothing: 14-26 ms a call with Brent's 72 PATH
-- folders, the most for a tool that isn't installed.

---@class utils.exe
local M = {}

-- Where the lookups are kept. Tests point it elsewhere.
M.file = vim.fs.joinpath(vim.fn.stdpath("cache"), "executables.json")

-- How long "not installed" is believed while PATH stays the same: a tool installed into a folder already on PATH
-- changes nothing a cheaper check could see.
M.missing_ttl = 24 * 60 * 60

---@class utils.exe.Entry
---@field path string|false the full path, false when not found
---@field at integer os.time() of the lookup
---@field path_key string sha256 of PATH at the lookup

---@type table<string, utils.exe.Entry>?
local entries
local save_pending = false

--- The remembered lookups, read from M.file once per session; empty when it's missing or unreadable.
---@return table<string, utils.exe.Entry>
local function load()
  if entries then
    return entries
  end
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(M.file), "\n"))
  end)
  entries = ok and type(data) == "table" and data or {}
  return entries
end

--- Writes the lookups to M.file, once per batch of lookups, on the next loop turn.
local function save()
  if save_pending then
    return
  end
  save_pending = true
  vim.schedule(function()
    save_pending = false
    pcall(vim.fn.mkdir, vim.fs.dirname(M.file), "p")
    pcall(vim.fn.writefile, { vim.json.encode(entries) }, M.file)
  end)
end

--- The full path of `name` on PATH, or nil. A path found before is trusted while the file is still there (one stat);
--- "not installed" for missing_ttl while PATH is unchanged. Anything else is looked up again.
---@param name string
---@return string?
function M.path(name)
  local all = load()
  local hit = all[name]
  local path_key = vim.fn.sha256(vim.env.PATH or "")
  if hit then
    if hit.path and vim.uv.fs_stat(hit.path) then
      return hit.path
    end
    if hit.path == false and hit.path_key == path_key and os.time() - hit.at < M.missing_ttl then
      return nil
    end
  end
  local found = vim.fn.exepath(name)
  all[name] = { path = found ~= "" and found or false, at = os.time(), path_key = path_key }
  save()
  return found ~= "" and found or nil
end

--- Whether `name` is on PATH, through M.path.
---@param name string
---@return boolean
function M.has(name)
  return M.path(name) ~= nil
end

--- Forgets what was loaded, so the next lookup reads M.file again. For tests.
function M.reset()
  entries = nil
end

return M
