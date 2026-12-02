-- Terminal only. In VSNeo, Visual Studio shows diagnostics, and VSNeo maps [d and ]d to its error navigation.
local icons = Utils.ui.icons.diagnostics

vim.diagnostic.config {
  float = {
    border = "rounded",
    source = true,
    focusable = false,
  },
  jump = { on_jump = vim.diagnostic.open_float },
  severity_sort = true,
  signs = {
    text = {
      [vim.diagnostic.severity.ERROR] = icons.Error,
      [vim.diagnostic.severity.WARN] = icons.Warn,
      [vim.diagnostic.severity.HINT] = icons.Hint,
      [vim.diagnostic.severity.INFO] = icons.Info,
    },
  },
  update_in_insert = true,
  underline = { severity = { vim.diagnostic.severity.ERROR, vim.diagnostic.severity.WARN } },
  -- Messages under the cursor's line only, until tiny-inline-diagnostic arrives in step 5.
  virtual_text = false,
  virtual_lines = { current_line = true },
}

---@param count integer
---@param severity? vim.diagnostic.Severity
local function diagnostic_goto(count, severity)
  return function()
    vim.diagnostic.jump { severity = severity, count = count }
  end
end

local map = vim.keymap.set
local severity = vim.diagnostic.severity

map("n", "gl", vim.diagnostic.open_float, { desc = "Line Diagnostic" })
map("n", "]d", diagnostic_goto(1), { desc = "Next Diagnostic" })
map("n", "[d", diagnostic_goto(-1), { desc = "Previous Diagnostic" })
map("n", "]e", diagnostic_goto(1, severity.ERROR), { desc = "Next Error" })
map("n", "[e", diagnostic_goto(-1, severity.ERROR), { desc = "Previous Error" })
map("n", "]w", diagnostic_goto(1, severity.WARN), { desc = "Next Warning" })
map("n", "[w", diagnostic_goto(-1, severity.WARN), { desc = "Previous Warning" })
