-- The config Obsidian's Vim Motions plugin starts Neovim with (Settings > Neovim configuration path:
-- ~/.config/nvim/obsidian-host.lua). The plugin runs it with --clean, which drops this folder from the runtimepath, so
-- put it back and run the normal init.lua. vim.g.obsidian must be set first: init.lua and lua/user/lazy.lua read it.
vim.g.obsidian = true

-- From this file's own path, not stdpath("config"): a GUI-started Obsidian may not have XDG_CONFIG_HOME.
local config = vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))
vim.opt.runtimepath:prepend(config)
vim.opt.runtimepath:append(config .. "/after")
dofile(config .. "/init.lua")
