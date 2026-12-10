return {
  "chrisgrieser/nvim-origami",
  event = "VeryLazy",
  -- Kept for its foldtext (the folded line highlighted, then its line, diagnostic and git counts), which works with
  -- any fold method. lua/plugins/treesitter.lua sets the folds: origami's LSP/Treesitter fold provider replaced them,
  -- and its Treesitter folds reparsed a whole XML file after every edit.
  opts = {
    useLspFoldsWithTreesitterFallback = { enabled = false },
    foldKeymaps = { setup = false },
    autoFold = { enabled = false },
  },
  config = function(_, opts)
    require("origami").setup(opts)
  end,
}
