local M = {}

---@alias user.Host "vsneo"|"obsidian"

---@return boolean
function M.is_vsneo()
  return vim.g.vsneo ~= nil
end

--- Obsidian's Vim Motions plugin runs this Neovim headless, started through obsidian-host.lua.
---@return boolean
function M.is_obsidian()
  return vim.g.obsidian ~= nil
end

--- The host that runs a restricted Neovim: only specs with `<host> = true` load, and nothing is installed. nil in the
--- terminal. VSNeo wins when both are set.
---@return user.Host?
function M.host()
  if M.is_vsneo() then
    return "vsneo"
  end
  return M.is_obsidian() and "obsidian" or nil
end

--- Puts lazy.nvim on the runtimepath, cloning it first in the terminal.
---@param is_guest boolean A host that shares the terminal's data folder and never installs into it
---@return boolean ok
function M.bootstrap(is_guest)
  local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
  if not vim.uv.fs_stat(lazypath) then
    if is_guest then
      -- VSNeo and Obsidian share the terminal's data folder and must never install into it.
      vim.notify("lazy.nvim is not installed: start the terminal Neovim once", vim.log.levels.ERROR)
      return false
    end
    local out = vim.fn.system {
      "git",
      "clone",
      "--filter=blob:none",
      "--branch=stable",
      "https://github.com/folke/lazy.nvim.git",
      lazypath,
    }
    if vim.v.shell_error ~= 0 then
      vim.api.nvim_echo({ { "Failed to clone lazy.nvim:\n", "ErrorMsg" }, { out, "WarningMsg" } }, true, {})
      return false
    end
  end
  vim.opt.rtp:prepend(lazypath)
  return true
end

--- Kept separate from setup() so tests can run lazy.nvim with these options and their own specs.
---@param host? user.Host
---@return LazyConfig
function M.opts(host)
  local is_guest = host ~= nil
  return {
    spec = { { import = "plugins" } },
    -- Plugins of my own: loaded from their checkout when it is here, else cloned from GitHub like any other.
    dev = { path = "D:/Personal/Github", fallback = true },
    defaults = {
      -- A host loads only specs that opt in (`vsneo = true`, `obsidian = true`). Visual Studio owns files, UI,
      -- insert mode and the debugger; Obsidian owns the window, so nothing there may draw or write on its own.
      cond = host and function(plugin)
        return plugin[host] == true
      end or nil,
    },
    install = { missing = not is_guest, colorscheme = { "stormy-night", "habamax" } },
    checker = { enabled = not is_guest, notify = false },
    change_detection = { enabled = not is_guest },
    rocks = { enabled = false },
    ui = { border = "rounded", backdrop = 25 },
    -- The lockfile lives in the config folder, which is this repo, so test and check runs rewrote it. Under
    -- NVIM_CONFIG_TEST it goes to the data folder instead, which tests and checks isolate in .tests/.
    lockfile = vim.env.NVIM_CONFIG_TEST == "1" and vim.fs.joinpath(vim.fn.stdpath("data"), "lazy-lock.json") or nil,
  }
end

function M.setup()
  local host = M.host()
  if not M.bootstrap(host ~= nil) then
    return
  end
  require("lazy").setup(M.opts(host))
end

return M
