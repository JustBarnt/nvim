-- tokyobones, a zenbones flavor. zenbones builds its colors with lush.
return {
  "zenbones-theme/zenbones.nvim",
  dependencies = { "rktjmp/lush.nvim" },
  lazy = false,
  priority = 1000,
  config = function()
    vim.cmd.colorscheme("tokyobones")
  end,
}
