-- Only what differs from nvim-lspconfig's lsp/tailwindcss.lua; the rest (its cmd, which prefers a project's own
-- node_modules/.bin server, the lint settings, tabSize) comes from there.
local util = require("lspconfig.util")

---@type vim.lsp.Config
return {
  -- Projects that use Tailwind only. lspconfig's root_dir falls back to .git (for Tailwind v4, which needs no config
  -- file), which would start the server in every repository for every file type below.
  root_dir = function(bufnr, on_dir)
    local root_files = {
      "tailwind.config.js",
      "tailwind.config.cjs",
      "tailwind.config.mjs",
      "tailwind.config.ts",
      "postcss.config.js",
      "postcss.config.cjs",
      "postcss.config.mjs",
      "postcss.config.ts",
    }
    local fname = vim.api.nvim_buf_get_name(bufnr)
    root_files = util.insert_package_json(root_files, "tailwindcss", fname)
    on_dir(vim.fs.dirname(vim.fs.find(root_files, { path = fname, upward = true })[1]))
  end,
  -- A list replaces lspconfig's (about 50 file types) rather than adding to it.
  filetypes = {
    "blade",
    "html",
    "php",
    "razor",
    -- css
    "css",
    "less",
    "postcss",
    "sass",
    "scss",
    -- js
    "javascript",
    "javascriptreact",
    "typescript",
    "typescriptreact",
    -- mixed
    "svelte",
  },
  settings = {
    tailwindCSS = {
      emmetCompletions = true,
      -- lspconfig's list plus "classes".
      classAttributes = { "class", "className", "class:list", "classList", "ngClass", "classes" },
    },
  },
}
