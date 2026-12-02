-- Return instead of os.exit: under VSNeo, exiting kills the Neovim process Visual Studio is attached to.
if vim.fn.has("nvim-0.13") ~= 1 then
  vim.api.nvim_echo({ { "This config requires Neovim 0.13+ (nightly)", "ErrorMsg" } }, true, {})
  return
end

-- Leaders must be set before lazy.nvim loads, or mappings in plugin specs bind the old leader.
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

require("user.lazy").setup()
