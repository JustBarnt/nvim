-- SVN signs, hunks and blame for working copies at work (D:/Personal/Github/svn-signs.nvim, :h svnsigns). Terminal
-- only: no vsneo = true. Git files stay with gitsigns: the SVN source is mini.diff's only source, so they fail to
-- attach. The keys are this config's choice, the same ones as Utils.git.gitsigns_on_attach; no stage keys, as SVN has
-- no index.
return {
  "nvim-mini/mini.diff",
  event = { "BufReadPost", "BufNewFile" },
  dependencies = { { "justbarnt/svn-signs.nvim", dev = true } },
  -- enabled, not cond: a spec's cond replaces defaults.cond, which keeps plugins out of VSNeo (lua/user/lazy.lua).
  -- Utils.exe: specs are read at every start, and the PATH search for a missing svn costs about 26 ms.
  enabled = Utils.exe.has("svn"),
  init = function()
    vim.api.nvim_create_autocmd("User", {
      group = vim.api.nvim_create_augroup("barnt/svn_keys", { clear = true }),
      pattern = "SvnSignsAttach",
      desc = "SVN keys in a working copy file",
      callback = function(ev)
        local function map(mode, lhs, plug, desc)
          vim.keymap.set(mode, lhs, "<Plug>(" .. plug .. ")", { buffer = ev.data.buf, desc = desc })
        end
        map("n", "]h", "SvnHunkNext", "Next Hunk")
        map("n", "[h", "SvnHunkPrev", "Previous Hunk")
        map({ "n", "x" }, "<leader>hr", "SvnHunkReset", "Reset Hunk")
        map("n", "<leader>hR", "SvnBufferReset", "Reset Buffer")
        map("n", "<leader>hp", "SvnOverlay", "Preview Hunks (Overlay)")
        map("n", "<leader>hd", "SvnDiffThis", "Diff This (BASE)")
        map("n", "<leader>hq", "SvnQuickfix", "Buffer Hunks to Quickfix")
        map("n", "<leader>hQ", "SvnQuickfixAll", "All Hunks to Quickfix")
        map("n", "<leader>hb", "SvnBlameLine", "Blame Line")
        map("n", "<leader>ugb", "SvnBlameToggle", "Toggle: Current Line Blame (SVN)")
        map({ "o", "x" }, "ih", "SvnHunkSelect", "Inner Hunk")
      end,
    })
  end,
  opts = function()
    return {
      source = require("svnsigns").source(),
      view = { style = "sign", signs = { add = "▎", change = "▎", delete = "▎" } },
      -- mini.diff maps these globally; the keys above are per buffer instead.
      mappings = {
        apply = "",
        reset = "",
        textobject = "",
        goto_first = "",
        goto_prev = "",
        goto_next = "",
        goto_last = "",
      },
    }
  end,
}
