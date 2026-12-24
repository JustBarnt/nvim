return {
  "folke/lazydev.nvim",
  ft = "lua",
  opts = {
    library = {
      -- Load luvit types when the `vim.uv` word is found
      { path = "${3rd}/luv/library", words = { "vim%.uv" } },
      { path = "snacks.nvim", words = { "Snacks" } },
      -- lazy.nvim's types (LazySpec, LazyPluginSpec) where a plugin spec or lazy.nvim is mentioned. "LazyVim" never
      -- appears in this config.
      { path = "lazy.nvim", words = { "lazy" } },
      { path = vim.fn.stdpath("config") .. "/.tests/deps/mini.nvim", words = { "MiniTest" }},
    },
  },
}
