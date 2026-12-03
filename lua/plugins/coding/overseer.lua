-- Tasks: builds whose errors land in quickfix (lua/utils/overseer.lua), plus what overseer discovers itself
-- (package.json scripts, cargo, just, make, ...). Watch-only processes use snacks terminals instead.
return {
  "stevearc/overseer.nvim",
  cmd = { "OverseerRun", "OverseerToggle", "OverseerOpen" },
  keys = {
    { "<leader>oo", "<CMD>OverseerToggle<CR>", desc = "Overseer Task List" },
    { "<leader>or", "<CMD>OverseerRun<CR>", desc = "Run Overseer Task" },
  },
  ---@module 'overseer'
  ---@type overseer.SetupOpts
  opts = {
    -- A debug session can run a task first (a build before debugging, in 5e).
    dap = true,
    output = { use_terminal = false, preserve_output = false },
    form = {
      min_width = 0.4,
      max_width = 0.9,
      min_height = 0.2,
      max_height = 0.9,
      border = "rounded",
    },
  },
  config = function(_, opts)
    require("overseer").setup(opts)
    Utils.overseer.setup()
  end,
}
