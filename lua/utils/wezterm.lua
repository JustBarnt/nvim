-- Talks to WezTerm, the terminal Neovim runs in, with escape sequences. Outside WezTerm it does nothing.

---@class utils.wezterm
local M = {}

--- Sets a WezTerm user variable, which WezTerm config can read (for example to pass keys through to Neovim).
---@param var string
---@param value string
function M.set_user_var(var, value)
  if not vim.env.WEZTERM_PANE then
    return
  end

  local seq = string.format("\027]1337;SetUserVar=%s=%s\007", var, vim.base64.encode(value))
  vim.api.nvim_ui_send(seq)
end

return M
