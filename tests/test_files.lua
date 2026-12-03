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

return T
