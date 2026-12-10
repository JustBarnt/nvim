-- Debugger: nvim-dap, with nvim-dap-ui for its windows and nvim-dap-virtual-text for values next to the code.
-- Terminal only: in VSNeo the same <leader>d letters drive Visual Studio's debugger (lua/user/keymaps_vsneo.lua).
-- Loads on its keys, or with easy-dotnet in a .NET folder, which registers its C# adapter
-- (lua/plugins/lsp/easy-dotnet.lua).

---@param method string
local function dap(method)
  return function()
    require("dap")[method]()
  end
end

---@param element string nvim-dap-ui element
local function show(element)
  return function()
    Utils.dap.show(element)
  end
end

return {
  {
    "mfussenegger/nvim-dap",
    dependencies = { "rcarriga/nvim-dap-ui", "theHamsta/nvim-dap-virtual-text" },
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
          require("dapui").eval()
        end,
        mode = { "n", "x" },
        desc = "Quick Watch",
      },
      {
        "<leader>du",
        function()
          require("dapui").toggle()
        end,
        desc = "Toggle Debug UI",
      },
      { "<leader>dw", show("watches"), desc = "Watches" },
      { "<leader>dl", show("scopes"), desc = "Locals" },
      { "<leader>dk", show("stacks"), desc = "Call Stack" },
      { "<leader>dD", show("breakpoints"), desc = "Breakpoints" },
      { "<leader>dR", show("repl"), desc = "REPL" },
    },
    config = function()
      Utils.dap.setup()
    end,
  },
  {
    "rcarriga/nvim-dap-ui",
    lazy = true,
    dependencies = { "nvim-neotest/nvim-nio" },
    -- The default layout: scopes, breakpoints, stacks and watches on the left, the REPL and console below.
    opts = {},
  },
  {
    "theHamsta/nvim-dap-virtual-text",
    lazy = true,
    opts = {},
  },
}
