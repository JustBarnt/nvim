-- Diagnostics drawn inline at the cursor's line. Replaces Neovim's virtual_lines from lua/user/diagnostics.lua,
-- which it turns off, so a message never shows twice.
return {
  "rachartier/tiny-inline-diagnostic.nvim",
  event = "VeryLazy",
  priority = 1000,
  opts = {
    options = {
      show_source = {
        enabled = true,
      },
      use_icons_from_diagnostics = true,
    },
  },
  config = function(_, opts)
    require("tiny-inline-diagnostic").setup(opts)
    vim.diagnostic.config { virtual_text = false, virtual_lines = false }
  end,
}
