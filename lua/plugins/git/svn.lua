-- SVN signs, hunks and blame for working copies at work (lua/utils/svn.lua). Terminal only: no vsneo = true. Git files
-- stay with gitsigns: the SVN source is the only source, so they fail to attach.
return {
  "nvim-mini/mini.diff",
  event = { "BufReadPost", "BufNewFile" },
  -- enabled, not cond: a spec's cond replaces defaults.cond, which keeps plugins out of VSNeo (lua/user/lazy.lua).
  -- Utils.exe: specs are read at every start, and the PATH search for a missing svn costs about 26 ms.
  enabled = Utils.exe.has("svn"),
  opts = function()
    return {
      source = Utils.svn.source(),
      view = { style = "sign", signs = { add = "▎", change = "▎", delete = "▎" } },
      -- mini.diff maps these globally; lua/utils/svn.lua maps its keys per buffer instead.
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
