-- ESLint already reports unused names, so TypeScript's "never read" copy (6133) would show each one twice.
local function without_unused(diagnostics)
  return vim.tbl_filter(function(diagnostic)
    return diagnostic.code ~= 6133
  end, diagnostics)
end

-- Both handlers: diagnostics arrive by pull or by push, depending on what the server offers.
---@type vim.lsp.Config
return {
  handlers = {
    ["textDocument/diagnostic"] = function(err, result, ctx)
      if result and result.items then
        result.items = without_unused(result.items)
      end
      vim.lsp.diagnostic.on_diagnostic(err, result, ctx)
    end,
    ["textDocument/publishDiagnostics"] = function(err, result, ctx)
      result.diagnostics = without_unused(result.diagnostics)
      vim.lsp.diagnostic.on_publish_diagnostics(err, result, ctx)
    end,
  },
}
