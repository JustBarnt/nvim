-- Return instead of os.exit: under VSNeo, exiting kills the Neovim process Visual Studio is attached to.
if vim.fn.has("nvim-0.13") ~= 1 then
  vim.api.nvim_echo({ { "This config requires Neovim 0.13+ (nightly)", "ErrorMsg" } }, true, {})
  return
end

-- Leaders must be set before lazy.nvim loads, or mappings in plugin specs bind the old leader.
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

_G.Utils = require("utils")

require("user.options")
require("user.filetypes")

if vim.g.vsneo then
  require("user.vsneo")
  require("user.keymaps_vsneo")
elseif not vim.g.obsidian then
  -- Obsidian runs this Neovim headless: no commands, diagnostics or windows of its own.
  require("user.keymaps_terminal")
  require("user.commands")
  require("user.diagnostics")
  Utils.focus.setup()
  Utils.npp.setup()
  Utils.vcxproj.setup()
end

require("user.keymaps")
require("user.autocmds")

require("user.lazy").setup()

if vim.g.obsidian then
  require("user.keymaps_obsidian")
end
