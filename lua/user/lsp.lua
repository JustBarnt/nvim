-- Every language server, formatter and debug adapter, and where it comes from. One entry per tool (adapters, like
-- formatters, have only `mason`; their nvim-dap setup is in lua/utils/dap.lua):
--   lsp             lspconfig name: enabled with vim.lsp.enable. Settings live in after/lsp/<lsp>.lua, named exactly so.
--   mason           mason package: installed when missing. Absent when the tool comes from elsewhere.
--   only_if_missing executable name: install the mason package only when no such executable is on PATH.
-- Not here: rust-analyzer (rustup, started by rustaceanvim) and Roslyn (started by easy-dotnet).

---@class user.Tool
---@field lsp? string
---@field mason? string
---@field only_if_missing? string

---@type user.Tool[]
return {
  -- language servers
  { lsp = "clangd", mason = "clangd", only_if_missing = "clangd" },
  { lsp = "cssls", mason = "css-lsp" },
  { lsp = "cssmodules_ls", mason = "cssmodules-language-server" },
  { lsp = "emmet_language_server", mason = "emmet-language-server" },
  { lsp = "eslint", mason = "eslint-lsp" },
  { lsp = "html", mason = "html-lsp" },
  { lsp = "intelephense", mason = "intelephense" },
  { lsp = "jsonls", mason = "json-lsp" },
  { lsp = "lemminx", mason = "lemminx" },
  { lsp = "lua_ls", mason = "lua-language-server" },
  { lsp = "neocmakelsp", mason = "neocmakelsp" },
  { lsp = "nushell" }, -- nu --lsp
  { lsp = "powershell_es", mason = "powershell-editor-services" },
  -- The Qt installation's qmlls, not Mason's (lua/utils/qml.lua).
  { lsp = "qmlls" },
  { lsp = "svelte", mason = "svelte-language-server" },
  { lsp = "taplo", mason = "taplo" },
  { lsp = "tailwindcss", mason = "tailwindcss-language-server" },
  { lsp = "tombi", mason = "tombi" },
  -- TypeScript 7's native LSP. lspconfig only accepts a tsc that reports version 7 or newer.
  { lsp = "tsc", mason = "tsc" },
  { lsp = "yamlls", mason = "yaml-language-server" },

  -- formatters (used by conform in step 4c)
  { mason = "stylua" },
  { mason = "clang-format" },
  { mason = "prettier" },
  { mason = "xmlformatter" },

  -- debug adapters (lua/utils/dap.lua)
  { mason = "codelldb" },
  { mason = "php-debug-adapter" },
}
