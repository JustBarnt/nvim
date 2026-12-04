-- Test bootstrap: nvim --headless --noplugin -u tests/minit.lua -c "lua MiniTest.run()"
-- Run from the repo root. Everything it downloads or writes stays in the git-ignored .tests/ folder.

local root = vim.fs.normalize(vim.fn.getcwd())
local cache = root .. "/.tests"

-- Child processes inherit this environment. The config dir is the real repo (XDG_CONFIG_HOME/<repo folder name>),
-- so the same tests work in the nvim-next worktree and in nvim after the merge. Data, state and cache are isolated
-- so a test run never touches the plugins, lockfile or shada of the Neovim you use.
vim.env.XDG_CONFIG_HOME = vim.fs.dirname(root)
vim.env.NVIM_APPNAME = vim.fs.basename(root)
vim.env.XDG_DATA_HOME = cache .. "/xdg/data"
vim.env.XDG_STATE_HOME = cache .. "/xdg/state"
vim.env.XDG_CACHE_HOME = cache .. "/xdg/cache"
-- The config skips Treesitter parser installs under this, so a test run compiles nothing.
vim.env.NVIM_CONFIG_TEST = "1"

local mini_path = cache .. "/deps/mini.nvim"
if not vim.uv.fs_stat(mini_path) then
  local out =
    vim.fn.system { "git", "clone", "--filter=blob:none", "https://github.com/nvim-mini/mini.nvim", mini_path }
  if vim.v.shell_error ~= 0 then
    error("Failed to clone mini.nvim:\n" .. out)
  end
end

vim.opt.rtp:prepend(mini_path)
vim.opt.rtp:prepend(root)
-- Set by scripts/check.ps1: the real data folder's site, for parsers Neovim doesn't bundle (PHP). Appended, so it only
-- adds what the test folders lack; nothing is installed there.
if vim.env.NVIM_TEST_PARSERS and vim.env.NVIM_TEST_PARSERS ~= "" then
  vim.opt.rtp:append(vim.env.NVIM_TEST_PARSERS)
end
require("mini.test").setup()
