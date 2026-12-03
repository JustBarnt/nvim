-- Debugger setup shared by every language: signs, the stopped-line highlight, and step keys that exist only while
-- a session runs. Adapters and launch configs come per language (5e-2 C++, 5e-3 C#, 5e-4 PHP).

---@class utils.dap
local M = {}

-- On the arrows while a session runs; with no session the arrows move the cursor again.
---@type { [1]: string, [2]: string, [3]: string }[] lhs, nvim-dap function, description
M.session_keys = {
  { "<Down>", "step_over", "Step Over" },
  { "<Right>", "step_into", "Step Into" },
  { "<Left>", "step_out", "Step Out" },
  { "<Up>", "restart_frame", "Restart Frame" },
}

local mapped = false

--- nvim-dap's on_session listener. It also fires when focus moves between sessions, and `new` is nil only once the
--- last session has ended, so the keys stay while any session runs.
---@param _ dap.Session?
---@param new dap.Session?
function M.on_session(_, new)
  if new and not mapped then
    for _, key in ipairs(M.session_keys) do
      vim.keymap.set("n", key[1], function()
        require("dap")[key[2]]()
      end, { desc = key[3] })
    end
    mapped = true
  elseif not new and mapped then
    for _, key in ipairs(M.session_keys) do
      pcall(vim.keymap.del, "n", key[1])
    end
    mapped = false
  end
end

--- Opens nvim-dap-view on one of its views. jump_to_view only works while the panel is open, and open() rebuilds
--- the panel, so it opens only when no window in this tab shows it.
---@param view dapview.Section
function M.show(view)
  local dap_view = require("dap-view")
  local open = vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(win)
    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "dap-view"
  end)
  if not open then
    dap_view.open()
  end
  dap_view.jump_to_view(view)
end

--- Asks for a condition, then sets a conditional breakpoint on the cursor line. An empty answer sets nothing.
function M.conditional_breakpoint()
  vim.ui.input({ prompt = "Breakpoint condition: " }, function(condition)
    if condition and condition ~= "" then
      require("dap").set_breakpoint(condition)
    end
  end)
end

function M.setup()
  vim.api.nvim_set_hl(0, "DapStoppedLine", { default = true, link = "Visual" })
  for name, sign in pairs(Utils.ui.icons.dap) do
    sign = type(sign) == "table" and sign or { sign }
    vim.fn.sign_define(
      "Dap" .. name,
      { text = sign[1], texthl = sign[2] or "DiagnosticInfo", linehl = sign[3], numhl = sign[3] }
    )
  end
  require("dap").listeners.on_session["user.dap"] = M.on_session
end

return M
