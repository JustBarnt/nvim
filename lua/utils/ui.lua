-- Icons shared by the UI plugins (signs, diagnostics, completion kinds, mason), so every place shows the same ones,
-- and the window bufferline switches buffers in.

---@class utils.ui
local M = {}

M.icons = {
  folds = {
    open = "󰅀",
    close = "󰅂",
  },
  misc = {
    bug = "",
    lsp = "󱁜 ",
    dots = "󰇘 ",
    branch = "",
    bullet = "• ",
    dot = " ",
    check = " ",
    chev = {
      down = " ",
      right = " ",
      up = " ",
    },
    file = "╼ ",
    hamburger = "󰍜 ",
    lock = " ",
    location = " ",
    info_i = " ",
    package = {
      installed = "󱧕 ",
      uninstalled = "󱧖 ",
      updates = "󰏗 ",
    },
  },
  ft = {
    octo = " ",
  },
  dap = {
    Stopped = { "󰁕 ", "DiagnosticWarn", "DapStoppedLine" },
    Breakpoint = " ",
    BreakpointCondition = " ",
    BreakpointRejected = { " ", "DiagnosticError" },
    LogPoint = ".>",
  },
  diagnostics = {
    Error = " ",
    Warn = " ",
    Hint = " ",
    Info = " ",
  },
  git = {
    added = " ",
    modified = " ",
    removed = " ",
  },
  kinds = {
    lsp = {
      Class = "",
      Color = "",
      Constant = "",
      Constructor = "",
      Enum = "",
      EnumMember = "",
      Event = "",
      Field = "",
      File = "",
      Folder = "",
      Function = "󰊕",
      Interface = "",
      Keyword = "",
      Method = "",
      Module = "",
      Operator = "",
      Property = "󰜢",
      Reference = "",
      Snippet = "󰲋",
      Struct = "",
      Text = "",
      TypeParameter = "",
      Unit = "",
      Value = "",
      Variable = "",
    },
    Array = " ",
    Boolean = "󰨙 ",
    Collapsed = " ",
    Control = " ",
    Namespace = "󰦮 ",
    Number = "󰎠 ",
    Object = " ",
    Package = " ",
    String = " ",
  },
}

--- The key groups, in which-key's spec form: the prefix and its name. which-key's spec names its groups from this
--- list and the cheat sheet (utils/cheatsheet.lua) makes a card of each, so the two never drift apart.
---@type { [1]: string, group: string }[]
M.key_groups = {
  { "<leader>b", group = "Buffers" },
  { "<leader>c", group = "Code" },
  { "<leader>d", group = "Debug" },
  { "<leader>f", group = "Files / Find and Replace" },
  { "<leader>g", group = "Git" },
  { "<leader>h", group = "Git Hunks" },
  { "<leader>n", group = "Notes" },
  { "<leader>o", group = "Overseer Tasks" },
  { "<leader>r", group = "Replace" },
  { "<leader>R", group = "Rust / Restart" },
  { "<leader>s", group = "Search" },
  { "<leader>t", group = "Terminal / Time-Machine" },
  { "<leader>u", group = "Toggles" },
  { "<leader>w", group = "Windows" },
  { "<leader>x", group = "Diagnostics / Lists" },
  { "[", group = "Previous" },
  { "]", group = "Next" },
  { "g", group = "LSP / Goto" },
  { "z", group = "Folds" },
}

---@type table<string, string[]|boolean>?
M.kind_filter = {
  default = {
    "Class",
    "Constructor",
    "Enum",
    "Field",
    "Function",
    "Interface",
    "Method",
    "Module",
    "Namespace",
    "Package",
    "Property",
    "Struct",
    "Trait",
  },
  markdown = false,
  help = false,
  -- you can specify a different filter for each filetype
  lua = {
    "Class",
    "Constructor",
    "Enum",
    "Field",
    "Function",
    "Interface",
    "Method",
    "Module",
    "Namespace",
    "Property",
    "Struct",
    "Trait",
  },
}

--- Whether a file buffer should open in the window: a normal window (not floating), without 'winfixbuf', showing a
--- file (buftype ""). Panels fail one of these: nvim-dap-view and Snacks' explorer set 'winfixbuf' (a switch fails
--- with E1513); debugger panels, the REPL and help are nofile or help buffers, which a switch would replace.
---@param win integer
---@return boolean
local function can_switch(win)
  if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
    return false
  end
  return not vim.wo[win].winfixbuf and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
end

--- Runs `fn` in a window that shows files: the current one when it does, else the previous window, else the first
--- such window of the tab. A bufferline click or <S-h>/<S-l> from a debugger panel opens the buffer in the code
--- window instead of failing (E1513) or replacing the panel.
---@param fn fun()
function M.in_main_window(fn)
  if can_switch(vim.api.nvim_get_current_win()) then
    return fn()
  end
  local candidates = { vim.fn.win_getid(vim.fn.winnr("#")) }
  vim.list_extend(candidates, vim.api.nvim_tabpage_list_wins(0))
  for _, win in ipairs(candidates) do
    if win ~= 0 and can_switch(win) then
      vim.api.nvim_set_current_win(win)
      return fn()
    end
  end
  vim.notify("No window here can show another buffer", vim.log.levels.WARN)
end

return M
