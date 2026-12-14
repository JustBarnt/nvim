local M = {}

---@return boolean
function M.is_vsneo()
  return vim.g.vsneo ~= nil
end

--- Puts lazy.nvim on the runtimepath, cloning it first in the terminal.
---@param is_vsneo boolean
---@return boolean ok
function M.bootstrap(is_vsneo)
  local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
  if not vim.uv.fs_stat(lazypath) then
    if is_vsneo then
      -- VSNeo shares the terminal's data folder and must never install into it.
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
---@param is_vsneo boolean
---@return LazyConfig
function M.opts(is_vsneo)
  return {
    spec = { { import = "plugins" } },
    defaults = {
      -- VSNeo loads only specs that opt in. Visual Studio owns files, UI, insert mode and the debugger.
      cond = is_vsneo and function(plugin)
        return plugin.vsneo == true
      end or nil,
    },
    install = { missing = not is_vsneo, colorscheme = { "stormy-night", "habamax" } },
    checker = { enabled = not is_vsneo, notify = false },
    change_detection = { enabled = not is_vsneo },
    rocks = { enabled = false },
    ui = { border = "rounded", backdrop = 25 },
    -- The lockfile lives in the config folder, which is this repo, so test and check runs rewrote it. Under
    -- NVIM_CONFIG_TEST it goes to the data folder instead, which tests and checks isolate in .tests/.
    lockfile = vim.env.NVIM_CONFIG_TEST == "1" and vim.fs.joinpath(vim.fn.stdpath("data"), "lazy-lock.json") or nil,
  }
end

function M.setup()
  local is_vsneo = M.is_vsneo()
  if not M.bootstrap(is_vsneo) then
    return
  end
  require("lazy").setup(M.opts(is_vsneo))
end

return M
