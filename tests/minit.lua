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
-- tests/run.lua gives each parallel worker its own state folder, so two children never write one shada or log at once.
vim.env.XDG_STATE_HOME = (vim.env.NVIM_TEST_STATE or "") ~= "" and vim.env.NVIM_TEST_STATE or cache .. "/xdg/state"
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

-- On Windows mini.test names a child's --listen pipe \\.\pipe\mininvim plus the last part of tempname()
-- (MiniTest.new_child_neovim, .tests/deps/mini.nvim/lua/mini/test.lua: "Make unique name for `--listen` pipe"). That
-- part is only a counter, so tests/run.lua's workers all asked for mininvim0, mininvim1, ... and one hung on another's
-- child. The process id makes the name unique per worker. Only this process sees the wrapper: children start --clean.
local tempname = vim.fn.tempname
vim.fn.tempname = function()
  return tempname() .. "-" .. vim.uv.os_getpid()
end

vim.opt.rtp:prepend(mini_path)
vim.opt.rtp:prepend(root)
-- slnview.nvim, which utils.vcxproj and utils.clangd require: its checkout, else the copy lazy.nvim cloned for a child.
for _, path in ipairs { "D:/Personal/Github/slnview.nvim", cache .. "/xdg/data/nvim-data/lazy/slnview.nvim" } do
  if vim.uv.fs_stat(path) then
    vim.opt.rtp:append(path)
    break
  end
end
-- Set by scripts/check.ps1: the real data folder's site, for parsers Neovim doesn't bundle (PHP). Appended, so it only
-- adds what the test folders lack; nothing is installed there.
if vim.env.NVIM_TEST_PARSERS and vim.env.NVIM_TEST_PARSERS ~= "" then
  vim.opt.rtp:append(vim.env.NVIM_TEST_PARSERS)
end
-- scripts/check.ps1's -File (paths, ;-separated) and -Filter (text in a case's name, any case). Unset: every case of
-- every file, mini.test's default.
local collect = {}
if vim.env.NVIM_TEST_FILES and vim.env.NVIM_TEST_FILES ~= "" then
  local files = vim.split(vim.env.NVIM_TEST_FILES, ";", { trimempty = true })
  collect.find_files = function()
    return files
  end
end
if vim.env.NVIM_TEST_FILTER and vim.env.NVIM_TEST_FILTER ~= "" then
  local filter = vim.env.NVIM_TEST_FILTER:lower()
  collect.filter_cases = function(case)
    -- desc[1] is the file; the rest are the sets and the case's own name.
    return table.concat(case.desc, " | ", 2):lower():find(filter, 1, true) ~= nil
  end
end
local execute = {}
-- Headless (scripts/check.ps1): mini.test's stdout reporter, which passes a run with no case. A -File or -Filter that
-- matches nothing is a mistake, so that run fails instead. A worker of tests/run.lua (NVIM_TEST_ALLOW_EMPTY) runs one
-- file, which a -Filter may well miss: it passes, and writes its case count for the runner, which fails the run only
-- when no file matched. Written before stdout.finish, which quits.
if #vim.api.nvim_list_uis() == 0 and (collect.find_files or collect.filter_cases) then
  local MiniTest = require("mini.test")
  local stdout = MiniTest.gen_reporter.stdout()
  local allow_empty = vim.env.NVIM_TEST_ALLOW_EMPTY == "1"
  local count = 0
  execute.reporter = {
    start = function(cases)
      count = #cases
      stdout.start(cases)
    end,
    update = stdout.update,
    finish = function()
      if allow_empty then
        io.stdout:write("\nNVIM_TEST_CASES " .. count .. "\n")
      elseif count == 0 then
        io.stdout:write("\n\nNo test case matched -File and -Filter.\n")
        vim.cmd("silent! 1cquit")
      end
      stdout.finish()
    end,
  }
end
require("mini.test").setup { collect = collect, execute = execute }

-- Headless: an error while collecting (a test file that doesn't parse, or fails as it loads) stops MiniTest.run before
-- it reaches the reporter that quits, and Neovim then waits forever: check.ps1's test run hung on one. Print it and
-- exit 1 instead.
if #vim.api.nvim_list_uis() == 0 then
  local run = MiniTest.run
  MiniTest.run = function(...)
    local ok, err = pcall(run, ...)
    if not ok then
      io.stdout:write("\nThe tests could not be collected:\n" .. tostring(err) .. "\n")
      vim.cmd("silent! 1cquit")
    end
  end
end
