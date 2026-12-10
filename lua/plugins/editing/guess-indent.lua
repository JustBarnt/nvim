-- Terminal only: in VSNeo, Visual Studio owns the file's indentation settings.
return {
  "nmac427/guess-indent.nvim",
  -- With the first file, not at startup: it guesses on BufReadPost, so loading before that is enough.
  event = { "BufReadPre", "BufNewFile" },
  opts = {},
}
