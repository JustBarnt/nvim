-- Undo history as a tree, with diffs. Reads Neovim's own undo files; undofile is on in lua/user/options.lua.
-- main's init also set the global undodir to ~/.local/state/nvim-data/time-machine/, which moved every file's undo
-- history there (and under nvim-data, even as nvim-next). Neovim's default undodir is kept instead.
return {
  "y3owk1n/time-machine.nvim",
  cmd = {
    "TimeMachineToggle",
    "TimeMachinePurgeBuffer",
    "TimeMachinePurgeAll",
    "TimeMachineLogShow",
    "TimeMachineLogClear",
  },
  -- A function, so the PATH search for delta (14 ms or more on Windows) runs when the plugin loads, not at every start:
  -- lazy.nvim reads every spec at startup.
  ---@module "time-machine"
  ---@return TimeMachine.Config
  opts = function()
    return { diff_tool = vim.fn.executable("delta") == 1 and "delta" or "native" }
  end,
  keys = {
    { "<leader>tm", "<CMD>TimeMachineToggle<CR>", desc = "Toggle Time-Machine" },
  },
}
