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
    keys = {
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
      {
        "<leader>dq",
        function()
          require("dap-view").hover()
        end,
        desc = "Quick Watch",
      },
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
