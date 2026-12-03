---@class utils.lsp
local M = {}

--- Whether mason should install a tool. A tool with `only_if_missing` is installed only when no such executable is
--- on PATH, so a system install (LLVM's or Visual Studio's clangd) wins when present.
---@param tool user.Tool
---@param installed boolean the mason package is already installed
---@param on_path boolean the `only_if_missing` executable is on PATH
---@return boolean
function M.wants_install(tool, installed, on_path)
  if not tool.mason or installed then
    return false
  end
  return not (tool.only_if_missing and on_path)
end

--- Client capabilities for every server: Neovim's, folding ranges, and blink.cmp's completion support.
---@return lsp.ClientCapabilities
function M.capabilities()
  local capabilities = vim.lsp.protocol.make_client_capabilities()
  capabilities.textDocument.foldingRange = {
    dynamicRegistration = true,
    lineFoldingOnly = true,
  }
  capabilities.textDocument.semanticTokens.multilineTokenSupport = true
  capabilities.textDocument.completion.completionItem.snippetSupport = true

  local ok, blink = pcall(require, "blink.cmp")
  if ok then
    capabilities = blink.get_lsp_capabilities(capabilities)
  end
  return capabilities
end

--- Turns on what each server supports, for one buffer.
---@param client vim.lsp.Client
---@param buf integer
function M.enable_features(client, buf)
  local methods = vim.lsp.protocol.Methods

  if client:supports_method(methods.textDocument_completion, buf) then
    vim.bo[buf].omnifunc = "v:lua.vim.lsp.omnifunc"
  end
  if client:supports_method(methods.textDocument_definition, buf) then
    vim.bo[buf].tagfunc = "v:lua.vim.lsp.tagfunc"
  end
  if client:supports_method(methods.textDocument_documentColor, buf) then
    pcall(vim.lsp.document_color.enable, true, buf, { style = "virtual" })
  end
  if client:supports_method(methods.textDocument_codeLens, buf) then
    pcall(vim.lsp.codelens.enable, true, { bufnr = buf })
  end

  -- Highlight the symbol under the cursor while it rests, clear it when the cursor moves.
  if client:supports_method(methods.textDocument_documentHighlight, buf) then
    local group = vim.api.nvim_create_augroup("barnt/lsp_doc_highlight_" .. buf, { clear = true })
    vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
      group = group,
      buffer = buf,
      desc = "Highlight the symbol under the cursor",
      callback = vim.lsp.buf.document_highlight,
    })
    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
      group = group,
      buffer = buf,
      desc = "Clear symbol highlights",
      callback = vim.lsp.buf.clear_references,
    })
  end
end

--- LSP keys for one buffer. Goto and symbol keys open snacks pickers; gra opens tiny-code-action.
---@param buf integer
---@param client_name string
function M.set_keymaps(buf, client_name)
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
  end
  ---@param name string snacks picker
  local function picker(name)
    return function()
      Snacks.picker[name]()
    end
  end

  -- stylua: ignore start
  map("n", "K",   vim.lsp.buf.hover,                 "Hover")
  map("i", "<C-s>", vim.lsp.buf.signature_help,       "Signature Help")
  map("n", "grn", vim.lsp.buf.rename,                "Symbol Rename")
  map("n", "grh", vim.lsp.buf.typehierarchy,         "Show Type Hierarchy")
  map("n", "gd",  picker("lsp_definitions"),         "Goto Definition")
  map("n", "gD",  picker("lsp_declarations"),        "Goto Declaration")
  map("n", "grr", picker("lsp_references"),          "Goto References")
  map("n", "grt", picker("lsp_type_definitions"),    "Goto Type Definition")
  map("n", "gri", picker("lsp_implementations"),     "Goto Implementation")
  map("n", "grc", picker("lsp_incoming_calls"),      "Incoming Calls")
  map("n", "gro", picker("lsp_outgoing_calls"),      "Outgoing Calls")
  map("n", "grs", picker("lsp_symbols"),             "Document Symbols")
  map({ "n", "v" }, "gra", function() require("tiny-code-action").code_action() end, "Code Actions")
  -- stylua: ignore end

  if client_name ~= "rust-analyzer" then
    return
  end

  -- Rust keys live under <leader>R, so <leader>rw stays replace-word in Rust buffers too.
  local function rust(args)
    return function()
      vim.cmd.RustLsp(args)
    end
  end
  -- stylua: ignore start
  map({ "n", "v" }, "gra", rust("codeAction"),               "Rust Code Actions")
  map("n", "K",            rust({ "hover", "actions" }),     "Rust Hover")
  map("n", "J",            rust("joinLines"),                "Join Lines")
  map("n", "<leader>Rr",   rust("runnables"),                "Show All Runnables")
  map("n", "<leader>RR",   rust({ "runnables", bang = true }), "Rerun Last Runnable")
  map("n", "<leader>Ru",   rust("run"),                      "Run (Current Position)")
  map("n", "<leader>Rd",   rust("debuggables"),              "Debuggables")
  map("n", "<leader>RD",   rust({ "debuggables", bang = true }), "Rerun Last Debuggable")
  map("n", "<leader>Rb",   rust("debug"),                    "Debug (current context)")
  map("n", "<leader>Rt",   rust("testables"),                "Testables")
  map("n", "<leader>RT",   rust({ "testables", bang = true }), "Rerun Last Testable")
  map("n", "<leader>Re",   rust("explainError"),             "Explain Error")
  map("n", "<leader>RE",   rust({ "explainError", "cycle" }), "Explain Error (cycle)")
  map("n", "<leader>Rc",   rust("openCargo"),                "Open Cargo.toml")
  map("n", "<leader>Rs",   rust("syntaxTree"),               "Syntax Tree")
  map("n", "<leader>Rw",   rust("reloadWorkspace"),          "Reload Workspace")
  map("n", "<leader>RS",   rust("ssr"),                      "Structural Search Replace")
  map("n", "<leader>RW",   rust("workspaceSymbol"),          "Workspace Symbol")
  map("n", "<leader>Rg",   rust("relatedDiagnostics"),       "Related Diagnostics")
  -- stylua: ignore end
end

return M
