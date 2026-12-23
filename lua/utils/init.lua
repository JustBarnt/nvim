--- `Utils.<name>` loads lua/utils/<name>.lua on first use.
---@class utils
---@field blink utils.blink
---@field cheatsheet utils.cheatsheet
---@field clangd utils.clangd
---@field cmake utils.cmake
---@field dap utils.dap
---@field dataflow utils.dataflow
---@field dotnet utils.dotnet
---@field exe utils.exe
---@field focus utils.focus
---@field files utils.files
---@field format utils.format
---@field git utils.git
---@field jira utils.jira
---@field lsp utils.lsp
---@field msvc utils.msvc
---@field npp utils.npp
---@field overseer utils.overseer
---@field qml utils.qml
---@field solution utils.solution
---@field solution_files utils.solution_files
---@field solution_view utils.solution_view
---@field statuslines utils.statusline
---@field svn utils.svn
---@field treesitter utils.treesitter
---@field ui utils.ui
---@field vcxproj utils.vcxproj
---@field wezterm utils.wezterm
---@field xml utils.xml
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
