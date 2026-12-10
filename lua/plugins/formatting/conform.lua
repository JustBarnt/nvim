-- Formatters run by conform, with the language server as fallback. Formatters come from mason (lua/user/lsp.lua)
-- except topiary, which is a cargo install (see README).
return {
  "stevearc/conform.nvim",
  -- No mason dependency: mason loads at startup (lua/plugins/lsp/mason.lua) and puts its formatters on PATH then.
  cmd = { "ConformInfo", "FormatAs" },
  keys = {
    {
      "grf",
      function()
        require("conform").format()
      end,
      mode = { "n", "x" },
      desc = "Format buffer or selection",
    },
    { "grF", ":FormatAs<CR>", mode = "x", desc = "Format selection as a filetype" },
  },
  init = function()
    vim.o.formatexpr = "v:lua.require'conform'.formatexpr()"
  end,
  ---@module "conform"
  ---@type conform.setupOpts
  opts = {
    default_format_opts = {
      timeout_ms = 500,
      async = true,
      quiet = false,
      lsp_format = "fallback",
    },
    formatters = {
      topiary_nu = {
        command = "topiary",
        args = { "format", "--language", "nu" },
      },
    },
    formatters_by_ft = {
      c = { "clang-format" },
      cpp = { "clang-format" },
      lua = { "stylua" },
      xml = { "xmlformatter" },
      json = { "prettier" },
      jsonc = { "prettier" },
      css = { "prettier" },
      html = { "prettier" },
      javascript = { "prettier" },
      typescript = { "prettier" },
      svelte = { "prettier" },
      nu = { "topiary_nu" },
    },
  },
  config = function(_, opts)
    require("conform").setup(opts)
    Utils.format.setup()
  end,
}
