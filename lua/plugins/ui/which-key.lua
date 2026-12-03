-- which-key: shows what a pending key can become, and names the <leader> groups. One meaning per prefix.
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  keys = {
    {
      "<leader>?",
      function()
        require("which-key").show { global = false }
      end,
      desc = "Buffer Keymaps",
    },
    {
      "<c-w><space>",
      function()
        require("which-key").show { keys = "<c-w>", loop = true }
      end,
      desc = "Window Hydra Mode",
    },
  },
  opts = {
    preset = "modern",
    expand = 1,
    plugins = {
      marks = false,
      registers = false,
    },
    keys = {
      scroll_down = "<C-n>",
      scroll_up = "<C-p>",
    },
    spec = {
      {
        mode = { "n", "v" },
        { "<leader>b", group = "Buffers" },
        { "<leader>c", group = "Code" },
        { "<leader>d", group = "Debug" },
        { "<leader>f", group = "Files / Find and Replace" },
        { "<leader>g", group = "Git" },
        { "<leader>h", group = "Git Hunks" },
        { "<leader>o", group = "Overseer Tasks" },
        { "<leader>r", group = "Replace" },
        { "<leader>R", group = "Rust / Restart" },
        { "<leader>s", group = "Search" },
        { "<leader>t", group = "Terminal / Time-Machine" },
        { "<leader>u", group = "Toggles" },
        {
          "<leader>w",
          group = "Windows",
          proxy = "<c-w>",
          expand = function()
            return require("which-key.extras").expand.win()
          end,
        },
        { "<leader>x", group = "Diagnostics / Lists" },
        { "[", group = "Previous" },
        { "]", group = "Next" },
        { "g", group = "LSP / Goto" },
        { "z", group = "Folds" },
      },
    },
  },
}
