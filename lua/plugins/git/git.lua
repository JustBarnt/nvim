return {
  {
    -- The maintained fork of sindrets/diffview.nvim (last commit 2024); its module is still "diffview".
    "dlyongemallo/diffview-plus.nvim",
    cmd = { "DiffviewOpen", "DiffviewFileHistory", "DiffviewClose", "DiffviewMergeFiles", "DiffviewDiffFiles" },
    keys = {
      { "<leader>gd", "<CMD>DiffviewOpen<CR>", desc = "Diff Working Tree" },
      { "<leader>gh", "<CMD>DiffviewFileHistory %<CR>", desc = "File History" },
      {
        "<leader>gb",
        function()
          vim.ui.input({ prompt = "Compare with: ", default = "main" }, function(branch)
            if branch and branch ~= "" then
              vim.cmd { cmd = "DiffviewOpen", args = { branch .. "...HEAD" } }
            end
          end)
        end,
        desc = "Compare Branch",
      },
      { "<leader>gq", "<CMD>DiffviewClose<CR>", desc = "Close Diff View" },
    },
  },
  {
    "NeogitOrg/neogit",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "dlyongemallo/diffview-plus.nvim",
      "folke/snacks.nvim",
    },
    cmd = "Neogit",
    keys = {
      { "<leader>gg", "<CMD>Neogit<CR>", desc = "Show Neogit" },
    },
    opts = {
      initial_branch_name = "main",
    },
  },
  {
    "lewis6991/gitsigns.nvim",
    -- With the first file, not at startup (about 14 ms): it only works on buffers.
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "▎" },
        topdelete = { text = "▎" },
        changedelete = { text = "▎" },
        untracked = { text = "▎" },
      },
      signs_staged = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "▎" },
        topdelete = { text = "▎" },
        changedelete = { text = "▎" },
      },
      attach_to_untracked = true,
      current_line_blame = true,
      current_line_blame_opts = { virt_text = true, virt_text_pos = "eol" },
      current_line_blame_formatter = "<author> | <author_time:%R> - <summary>",
      on_attach = Utils.git.gitsigns_on_attach,
    },
  },
}
