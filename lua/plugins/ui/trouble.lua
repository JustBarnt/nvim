-- Loads on its keys, :Trouble, or the picker's <C-t>: not with snacks at startup.
return {
  "folke/trouble.nvim",
  cmd = "Trouble",
  specs = {
    {
      "folke/snacks.nvim",
      opts = function(_, opts)
        return vim.tbl_deep_extend("force", opts or {}, {
          picker = {
            -- trouble's own action, required when it runs: requiring trouble.sources.snacks here, while snacks'
            -- options are built at startup, loaded trouble with snacks.
            actions = {
              trouble_open = {
                action = function(picker)
                  return require("trouble.sources.snacks").actions.trouble_open.action(picker)
                end,
                desc = "smart-open-with-trouble",
              },
            },
            win = {
              input = {
                keys = {
                  ["<C-t>"] = {
                    "trouble_open",
                    mode = { "n", "i" },
                  },
                },
              },
            },
          },
        })
      end,
    },
  },
  keys = {
    { "<leader>xx", "<CMD>Trouble diagnostics toggle filter.buf=0<CR>", desc = "Buffer Diagnostics (Trouble)" },
    { "<leader>xX", "<CMD>Trouble diagnostics toggle<CR>", desc = "Diagnostics (Trouble)" },
    { "<leader>xl", "<CMD>Trouble loclist toggle<CR>", desc = "Location List (Trouble)" },
    { "<leader>xq", "<CMD>Trouble qflist toggle<CR>", desc = "Quickfix List (Trouble)" },
  },
  opts = {
    modes = {
      lsp = {
        win = { position = "right" },
      },
    },
  },
}
