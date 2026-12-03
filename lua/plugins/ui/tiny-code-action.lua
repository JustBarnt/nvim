-- Code actions in a snacks picker, with a diff preview of what each action changes.
return {
  "rachartier/tiny-code-action.nvim",
  dependencies = {
    "nvim-lua/plenary.nvim",
    "folke/snacks.nvim",
  },
  event = "LspAttach",
  opts = {
    -- main checked executable("delte"), so the delta preview was never used.
    backend = vim.fn.executable("delta") == 1 and "delta" or "vim",
    picker = "snacks",
  },
}
