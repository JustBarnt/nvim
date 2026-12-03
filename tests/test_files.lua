local files = dofile("lua/utils/files.lua")

local eq = MiniTest.expect.equality

local dir ---@type string

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")
    end,
    post_case = function()
      vim.fn.delete(dir, "rf")
    end,
  },
}

--- Writes exact bytes, so line endings are what the test says.
---@param name string
---@param bytes string
---@return string path
local function write(name, bytes)
  local path = vim.fs.joinpath(dir, name)
  local f = assert(io.open(path, "wb"))
  f:write(bytes)
  f:close()
  return path
end

T["line_count"] = MiniTest.new_set()

T["line_count"]["counts like Neovim"] = function()
  eq(files.line_count(write("lf", "a\nb\n")), 2)
  eq(files.line_count(write("no_final_newline", "a\nb")), 2)
  eq(files.line_count(write("crlf", "a\r\nb\r\n")), 2)
  eq(files.line_count(write("empty", "")), 0)
end

-- A lone \r is a line break in Notepad++ but not in Neovim; the count follows Neovim.
T["line_count"]["a lone carriage return is not a line"] = function()
  eq(files.line_count(write("cr", "a\rb\n")), 1)
end

T["line_count"]["across 1 MB chunks"] = function()
  local line = string.rep("x", 99) .. "\n"
  eq(files.line_count(write("big", string.rep(line, 30000))), 30000)
end

T["line_count"]["recounts when the file changes"] = function()
  local path = write("changing", "a\n")
  eq(files.line_count(path), 1)
  write("changing", "a\nb\nc\n")
  eq(files.line_count(path), 3)
end

T["line_count"]["nil for a folder or a missing file"] = function()
  eq(files.line_count(dir), nil)
  eq(files.line_count(vim.fs.joinpath(dir, "missing")), nil)
end

T["read_lines"] = MiniTest.new_set()

--- 30,000 lines, each holding its own number: past the 10,000-line offset step, so reads seek mid-file.
local function numbered(name, ending)
  local parts = {}
  for i = 1, 30000 do
    parts[i] = "line " .. i .. (ending or "\n")
  end
  return write(name, table.concat(parts))
end

T["read_lines"]["reads a range from the middle, past recorded offsets"] = function()
  local path = numbered("numbered")
  eq(files.read_lines(path, 25000, 25002), { "line 25000", "line 25001", "line 25002" })
end

T["read_lines"]["reads at an offset boundary and at the top"] = function()
  local path = numbered("bounds")
  eq(files.read_lines(path, 10000, 10001), { "line 10000", "line 10001" })
  eq(files.read_lines(path, 1, 2), { "line 1", "line 2" })
end

T["read_lines"]["stops at the end of the file"] = function()
  eq(files.read_lines(numbered("tail"), 29999, 30005), { "line 29999", "line 30000" })
end

T["read_lines"]["drops CRLF's carriage return"] = function()
  eq(files.read_lines(numbered("crlf_numbered", "\r\n"), 20001, 20001), { "line 20001" })
end

T["read_lines"]["cuts long lines"] = function()
  eq(files.read_lines(write("long", string.rep("x", 10) .. "\n"), 1, 1, 4), { "xxxx..." })
end

return T
