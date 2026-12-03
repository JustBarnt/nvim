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
  ---@module "time-machine"
  ---@type TimeMachine.Config
  opts = {
    diff_tool = vim.fn.executable("delta") == 1 and "delta" or "native",
  },
  keys = {
    { "<leader>tm", "<CMD>TimeMachineToggle<CR>", desc = "Toggle Time-Machine" },
  },
}
