-- Line counts and line ranges of files on disk, read in chunks and never whole, for the picker's preview of files
-- too big to load (lua/plugins/ui/snacks.lua).

---@class utils.files
local M = {}

-- Every STEP lines, the byte offset where the next line starts. Recorded during the count, so reading lines near
-- line N later seeks to the nearest offset instead of reading from the top of the file.
local STEP = 10000

---@class utils.files.Scan
---@field size integer
---@field mtime integer
---@field lines integer
---@field offsets table<integer, integer> offsets[k] = byte offset (0-based) of line k * STEP + 1

---@type table<string, utils.files.Scan>
local scans = {}

--- Reads a file once in 1 MB chunks: counts its lines and records the offsets. Cached by path, size and mtime.
---@param path string
---@return utils.files.Scan?
local function scan(path)
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" then
    return nil
  end
  local cached = scans[path]
  if cached and cached.size == stat.size and cached.mtime == stat.mtime.sec then
    return cached
  end

  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local lines, base, last = 0, 0, nil
  local offsets = {}
  while true do
    local chunk = file:read(1024 * 1024)
    if not chunk then
      break
    end
    local start = 1
    while true do
      local nl = chunk:find("\n", start, true)
      if not nl then
        break
      end
      lines = lines + 1
      if lines % STEP == 0 then
        -- The byte after this newline is where line lines + 1 starts.
        offsets[lines / STEP] = base + nl
      end
      start = nl + 1
    end
    base = base + #chunk
    last = chunk:sub(-1)
  end
  file:close()
  -- A last line without a trailing newline is still a line.
  if last and last ~= "\n" then
    lines = lines + 1
  end

  local result = { size = stat.size, mtime = stat.mtime.sec, lines = lines, offsets = offsets }
  scans[path] = result
  return result
end

--- Number of lines in a file, counted the way Neovim counts them (by "\n", so a CRLF file counts once per line).
--- Never loads the file whole, so even a file too big to preview is counted.
---@param path string
---@return integer? lines, nil when the file cannot be read
function M.line_count(path)
  local result = scan(path)
  return result and result.lines
end

--- Lines first..last (1-based, inclusive) of a file, without reading the lines before them from the top: seeks to
--- the nearest recorded offset first. A trailing "\r" (CRLF) is removed; lines longer than max_len are cut and end
--- in "...".
---@param path string
---@param first integer
---@param last integer
---@param max_len? integer
---@return string[]? lines, nil when the file cannot be read
function M.read_lines(path, first, last, max_len)
  local result = scan(path)
  if not result then
    return nil
  end
  local file = io.open(path, "rb")
  if not file then
    return nil
  end

  local k = math.floor((first - 1) / STEP)
  while k > 0 and not result.offsets[k] do
    k = k - 1
  end
  local line_no = k * STEP + 1
  file:seek("set", k > 0 and result.offsets[k] or 0)

  local out = {}
  for line in file:lines() do
    if line_no > last then
      break
    end
    if line_no >= first then
      line = line:gsub("\r$", "")
      if max_len and #line > max_len then
        line = line:sub(1, max_len) .. "..."
      end
      table.insert(out, line)
    end
    line_no = line_no + 1
  end
  file:close()
  return out
end

return M
