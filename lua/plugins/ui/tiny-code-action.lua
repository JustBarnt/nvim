-- Code actions in a snacks picker, with a diff preview of what each action changes.
return {
  "rachartier/tiny-code-action.nvim",
  dependencies = {
    "nvim-lua/plenary.nvim",
    "folke/snacks.nvim",
  },
  event = "LspAttach",
  -- A function, so the PATH search for delta (14 ms or more on Windows) runs on the first LspAttach, not at every
  -- start: lazy.nvim reads every spec at startup.
  opts = function()
    return {
      backend = vim.fn.executable("delta") == 1 and "delta" or "vim",
      picker = "snacks",
    }
  end,
}
