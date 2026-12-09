return {
  "nvim-mini/mini.diff",
  event = { "BufReadPost", "BufNewFile" },
  enabled = vim.fn.executable("svn") == 1,
  opts = {},
}
