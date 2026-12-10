-- Debugger: nvim-dap, with nvim-dap-view for its windows and inline values. Terminal only: in VSNeo the same
-- <leader>d letters drive Visual Studio's debugger (lua/user/keymaps_vsneo.lua). Loads on its keys, or with
-- easy-dotnet in a .NET folder, which registers its C# adapter (lua/plugins/lsp/easy-dotnet.lua).

---@param method string
local function dap(method)
  return function()
    require("dap")[method]()
  end
end

---@param view dapview.Section
local function show(view)
  return function()
    Utils.dap.show(view)
  end
end

return {
  {
    "mfussenegger/nvim-dap",
    dependencies = { "igorlfs/nvim-dap-view" },
    init = function()
      -- At startup, not in keys: a lazy key would load nvim-dap on the first click anywhere. Utils.dap loads it on
      -- the first margin click.
      vim.keymap.set("n", "<LeftMouse>", Utils.dap.margin_click, { expr = true, desc = "Click (margin: Breakpoint)" })
    end,
    keys = {
      -- Visual Studio's keys. Windows Terminal takes F11 (full screen) unless it is unbound there.
      { "<F5>", dap("continue"), desc = "Continue / Start" },
      { "<S-F5>", dap("terminate"), desc = "Terminate" },
      { "<C-S-F5>", dap("restart"), desc = "Restart" },
      { "<F9>", dap("toggle_breakpoint"), desc = "Toggle Breakpoint" },
      { "<F10>", dap("step_over"), desc = "Step Over" },
      { "<C-F10>", dap("run_to_cursor"), desc = "Run to Cursor" },
      { "<F11>", dap("step_into"), desc = "Step Into" },
      { "<S-F11>", dap("step_out"), desc = "Step Out" },
      -- Visual Studio has no key for this; next to the step keys.
      { "<C-S-F11>", dap("restart_frame"), desc = "Restart Frame" },
      { "<leader>db", dap("toggle_breakpoint"), desc = "Toggle Breakpoint" },
      -- VSNeo's <leader>dB enables/disables a breakpoint; nvim-dap has no disabled state.
      { "<leader>dB", Utils.dap.conditional_breakpoint, desc = "Conditional Breakpoint" },
      { "<leader>dc", dap("continue"), desc = "Continue / Start" },
      { "<leader>dC", dap("run_to_cursor"), desc = "Run to Cursor" },
      { "<leader>di", dap("step_into"), desc = "Step Into" },
      { "<leader>do", dap("step_out"), desc = "Step Out" },
      { "<leader>dO", dap("step_over"), desc = "Step Over" },
      { "<leader>dr", dap("restart"), desc = "Restart" },
      { "<leader>dt", dap("terminate"), desc = "Terminate" },
      { "<leader>dp", dap("pause"), desc = "Pause" },
      -- In visual mode, the selection's value. While stopped, K shows the same (lua/utils/dap.lua).
      { "<leader>dq", Utils.dap.hover, mode = { "n", "x" }, desc = "Quick Watch" },
      { "<leader>dw", show("watches"), desc = "Watches" },
      { "<leader>dl", show("scopes"), desc = "Locals" },
      { "<leader>dk", show("threads"), desc = "Call Stack" },
      { "<leader>dD", show("breakpoints"), desc = "Breakpoints" },
      { "<leader>dR", show("repl"), desc = "REPL" },
    },
    config = function()
      Utils.dap.setup()
    end,
  },
  {
    "igorlfs/nvim-dap-view",
    version = "1.*",
    lazy = true,
    ---@module 'dap-view'
    ---@type dapview.Config
    opts = {
      winbar = { controls = { enabled = true } },
      -- Opens with a session and closes when it ends.
      auto_toggle = true,
      follow_tab = true,
      -- Values next to the code, in place of nvim-dap-virtual-text.
      virtual_text = { enabled = true },
    },
    config = function(_, opts)
      require("dap-view").setup(opts)
      -- Its prompts edit in place, over the line, rather than in Snacks.input.
      Utils.dap.wrap_input()
    end,
  },
}
