-- which-key: shows what a pending key can become, and names the <leader> groups. One meaning per prefix.
return {
  "folke/which-key.nvim",
  obsidian = true,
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
  },
  -- The group names come from Utils.ui.key_groups, which the cheat sheet reads too; only which-key's own extras
  -- (the <leader>w proxy) are added here.
  config = function(_, opts)
    local extras = {
      ["<leader>w"] = {
        proxy = "<c-w>",
        expand = function()
          return require("which-key.extras").expand.win()
        end,
      },
    }
    local groups = { mode = { "n", "v" } }
    for _, g in ipairs(Utils.ui.key_groups) do
      table.insert(groups, vim.tbl_extend("force", { g[1], group = g.group }, extras[g[1]] or {}))
    end
    opts.spec = { groups }
    require("which-key").setup(opts)
  end,
}
