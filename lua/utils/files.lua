---@class utils.files
local M = {}

---@type table<string, { size: integer, mtime: integer, lines: integer }>
local line_cache = {}

--- Number of lines in a file, counted the way Neovim counts them (by "\n", so a CRLF file counts once per line).
--- Reads in 1 MB chunks, so even a file too big to preview is counted without loading it whole. Cached by path,
--- size and modification time.
---@param path string
---@return integer? lines, nil when the file cannot be read
function M.line_count(path)
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" then
    return nil
  end
  local cached = line_cache[path]
  if cached and cached.size == stat.size and cached.mtime == stat.mtime.sec then
    return cached.lines
  end

  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local lines, last = 0, nil
  while true do
    local chunk = file:read(1024 * 1024)
    if not chunk then
      break
    end
    local _, n = chunk:gsub("\n", "")
    lines = lines + n
    last = chunk:sub(-1)
  end
  file:close()
  -- A last line without a trailing newline is still a line.
  if last and last ~= "\n" then
    lines = lines + 1
  end

  line_cache[path] = { size = stat.size, mtime = stat.mtime.sec, lines = lines }
  return lines
end

return M
