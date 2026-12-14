-- lazy.nvim imports this file and lua/plugins/*.lua; folders under lua/plugins/ need their own import.
return {
  { import = "plugins.ui" },
  { import = "plugins.editing" },
  { import = "plugins.coding" },
  { import = "plugins.lsp" },
  { import = "plugins.formatting" },
  { import = "plugins.git" },
  { import = "plugins.dap" },
  { import = "plugins.notes" },
}
