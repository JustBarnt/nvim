---@type vim.lsp.Config
return {
  bundle_path = vim.fn.stdpath("data") .. "/mason/packages/powershell-editor-services",
  -- PowerShell Editor Services' semantic tokens override Treesitter highlighting with worse colors.
  on_init = function(client)
    client.server_capabilities.semanticTokensProvider = nil
  end,
}
