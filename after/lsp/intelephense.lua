---@type vim.lsp.Config
return {
  cmd = { "intelephense", "--stdio" },
  root_markers = { ".git", "composer.json", ".svn" },
  -- CakePHP's .ctp views are php too: Neovim gives them that filetype.
  filetypes = { "php" },
  init_options = {
    licenseKey = "~/intelephense/licence.txt",
  },
  settings = {
    intelephense = {
      files = {
        associations = { "*.php", "*.inc.php" },
      },
    },
  },
}
