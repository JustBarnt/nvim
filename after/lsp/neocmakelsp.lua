-- neocmakelsp completes only with snippet support, which Utils.lsp.capabilities turns on for every server.
---@type vim.lsp.Config
return {
  cmd = { "neocmakelsp", "stdio" },
  filetypes = { "cmake" },
  root_markers = { ".neocmake.toml", ".git", "build", "cmake" },
}
