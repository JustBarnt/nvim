return {
  "neovim/nvim-lspconfig",
  -- Provides the lsp/<name>.lua configs that vim.lsp.enable reads; our own settings are in after/lsp/.
  lazy = false,
  dependencies = { "mason-org/mason.nvim" },
  config = function()
    vim.lsp.config("*", { capabilities = Utils.lsp.capabilities() })
    Utils.clangd.setup()

    for _, tool in ipairs(require("user.lsp")) do
      if tool.lsp then
        vim.lsp.enable(tool.lsp)
      end
    end

    -- Icons before the kind names in completion menus that use the protocol's labels.
    local kinds = vim.lsp.protocol.CompletionItemKind
    local icons = Utils.ui.icons.kinds.lsp
    for i, kind in ipairs(kinds) do
      kinds[i] = icons[kind] and (icons[kind] .. " " .. kind) or kind
    end

    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("barnt/lsp_attach", { clear = true }),
      desc = "LSP keys and features for the attached buffer",
      callback = function(ev)
        local client = vim.lsp.get_client_by_id(ev.data.client_id)
        if not client then
          return
        end
        Utils.lsp.enable_features(client, ev.buf)
        Utils.lsp.set_keymaps(ev.buf, client.name)
      end,
    })
  end,
}
