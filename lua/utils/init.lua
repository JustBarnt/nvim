--- `Utils.<name>` loads lua/utils/<name>.lua on first use.
---@class utils
---@field blink utils.blink
---@field cheatsheet utils.cheatsheet
---@field clangd utils.clangd
---@field cmake utils.cmake
---@field dap utils.dap
---@field dataflow utils.dataflow
---@field dotnet utils.dotnet
---@field focus utils.focus
---@field files utils.files
---@field format utils.format
---@field git utils.git
---@field lsp utils.lsp
---@field msvc utils.msvc
---@field overseer utils.overseer
---@field treesitter utils.treesitter
---@field ui utils.ui
---@field wezterm utils.wezterm
local M = {}

setmetatable(M, {
  __index = function(t, k)
    local ok, mod = pcall(require, "utils." .. k)
    if not ok then
      vim.notify(string.format("Utility module 'utils.%s' not found", k), vim.log.levels.ERROR)
      return nil
    end
    t[k] = mod
    return t[k]
  end,
})

--- True when Neovim runs on Windows, from libuv's OS name.
function M.is_win()
  return vim.uv.os_uname().sysname:find("Windows") ~= nil
end

return M
