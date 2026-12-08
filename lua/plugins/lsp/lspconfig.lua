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

    -- Replaces lspconfig's :LspInfo, an alias for :checkhealth vim.lsp, which shows no executable or environment for a
    -- server whose cmd is a function (clangd's).
    vim.api.nvim_create_user_command("LspInfo", function(opts)
      Utils.lsp.info(opts.bang)
    end, { bang = true, desc = "LSP clients: server, executable, environment, root (! for every client)" })

    -- lspconfig defines :LspRestart only on Neovim versions without the built-in :lsp; this one starts the servers
    -- fresh (Utils.lsp.restart).
    vim.api.nvim_create_user_command("LspRestart", function(opts)
      Utils.lsp.restart(opts.args)
    end, {
      nargs = "?",
      complete = function()
        return vim.tbl_map(function(client)
          return client.name
        end, vim.lsp.get_clients { bufnr = 0 })
      end,
      desc = "Restart the buffer's LSP clients (or the one named), started fresh",
    })
    vim.keymap.set("n", "<leader>cR", "<CMD>LspRestart<CR>", { desc = "Restart LSP" })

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
