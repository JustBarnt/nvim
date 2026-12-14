-- obsidian.nvim for the SecondBrain vault (lua/utils/notes.lua). Terminal only: no vsneo = true. It loads for a note in
-- the vault, :Obsidian or a <leader>n key; other Markdown files never load it.
local vault = Utils.notes.vault

---@param cmd string
local function obsidian(cmd)
  return "<CMD>Obsidian " .. cmd .. "<CR>"
end

return {
  "obsidian-nvim/obsidian.nvim",
  version = "*",
  -- enabled, not cond: a spec's cond replaces defaults.cond, which keeps plugins out of VSNeo (lua/user/lazy.lua).
  enabled = Utils.notes.has_vault(),
  cmd = "Obsidian",
  event = { "BufReadPre " .. vault .. "/*.md", "BufNewFile " .. vault .. "/*.md" },
  init = function()
    Utils.notes.setup_buffers()
  end,
  config = function(_, opts)
    require("obsidian").setup(opts)
    -- Private: obsidian.util.write_file (lua/obsidian/util.lua), which every note write ends in (Note.save, so new
    -- notes, daily notes and their templates). It opens the file in text mode, which on Windows writes CRLF, so every
    -- note obsidian.nvim created was CRLF. Binary mode writes the LF the vault uses. Checked against v3.16.10.
    require("obsidian.util").write_file = function(file, contents)
      local fd = assert(io.open(file, "wb"))
      fd:write(contents)
      fd:close()
    end
  end,
  keys = {
    { "<leader>nd", obsidian("today"), desc = "Daily Note: Today" },
    { "<leader>ny", obsidian("yesterday"), desc = "Daily Note: Yesterday" },
    { "<leader>nt", obsidian("tomorrow"), desc = "Daily Note: Tomorrow" },
    { "<leader>nD", obsidian("dailies"), desc = "Daily Notes" },
    { "<leader>nf", obsidian("quick_switch"), desc = "Find Note" },
    { "<leader>ng", obsidian("search"), desc = "Grep Notes" },
    { "<leader>nb", obsidian("backlinks"), desc = "Backlinks" },
    { "<leader>nr", obsidian("rename"), desc = "Rename Note (Fixes Links)" },
    { "<leader>n#", obsidian("tags"), desc = "Tags" },
    { "<leader>no", obsidian("open"), desc = "Open in Obsidian" },
  },
  opts = {
    legacy_commands = false,
    workspaces = { { name = "SecondBrain", path = vault } },
    -- Off: on every save obsidian.nvim would rewrite the frontmatter with its own id and aliases keys, in its own
    -- layout. The vault's templates write the frontmatter, and notes keep what Obsidian wrote.
    frontmatter = { enabled = false },
    -- The vault's settings (.obsidian/daily-notes.json, templates.json): the same folders, formats and template.
    templates = { folder = "Templates", date_format = "YYYY-MM-DD", time_format = "HH:mm" },
    daily_notes = {
      folder = "Daily",
      -- Daily/2026/Dec/2026-12-14.md. The folders are part of the format, as in Obsidian; the note's id and title are
      -- the file name alone, and MMM comes from obsidian.nvim's own English month names, whatever the locale.
      date_format = "YYYY/MMM/YYYY-MM-DD",
      template = "Daily.md",
      -- The template writes the tags; the default adds daily-notes.
      default_tags = {},
      -- Yesterday and tomorrow are the calendar days, weekends included; true skips from Monday back to Friday.
      workdays_only = false,
    },
    attachments = { folder = "Attachments" },
    note_id_func = Utils.notes.note_id,
    link = { style = "wiki" },
    picker = { name = "snacks.picker" },
    -- The Tasks plugin's states: open and done. The others are obsidian.nvim's own and Tasks ignores them.
    checkbox = { order = { " ", "x" } },
    -- obsidian.nvim's statusline item only fills b:obsidian_status, which utils/statusline.lua doesn't show.
    statusline = { enabled = false },
    -- vim.NIL, not {}: obsidian deep-merges ui into its defaults, so {} keeps its own colors over the theme's
    -- Obsidian* groups. Its merge turns vim.NIL into "unset".
    ui = { hl_groups = vim.NIL },
  },
}
