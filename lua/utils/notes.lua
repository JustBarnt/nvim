-- The Obsidian vault's side of obsidian.nvim (lua/plugins/notes/obsidian.lua): where the vault is, how a new note is
-- named, and the buffer settings that keep Obsidian and Obsidian Sync from seeing anything Obsidian wouldn't write.

---@class utils.notes
local M = {}

-- The SecondBrain vault. The spec is disabled on a machine without it.
M.vault = "D:/Obsidian/SecondBrain"

--- Whether the vault exists on this machine. A stat, cheap enough for a spec that is read at every start.
---@param vault? string defaults to M.vault
---@return boolean
function M.has_vault(vault)
  return vim.uv.fs_stat(vault or M.vault) ~= nil
end

--- A new note's file name, without `.md`: the title as typed, as Obsidian names a note. obsidian.nvim's own choices
--- are a random id or a slug, both unlike the vault's names. Drops the characters Obsidian refuses in a file name
--- (`\ / : * ? " < > |`, which Windows refuses too, and `# ^ [ ]`, which break links), and falls back to a time stamp
--- when nothing is left.
---@param title? string
---@return string
function M.note_id(title)
  local id = vim.trim((title or ""):gsub('[\\/:%*%?"<>|#%^%[%]]', ""):gsub("%s+", " "))
  return id ~= "" and id or os.date("%Y%m%d%H%M%S") --[[@as string]]
end

--- Settings for the vault's buffers, set before obsidian.nvim loads so they hold for every way a note is opened.
--- - A new note is LF, as every note in the vault is: the Windows default (`fileformats=dos,unix`) makes it CRLF, and
---   the rollover plugin splits lines on "\n", so a CRLF note's carried tasks are never removed from it.
--- - `backupcopy=yes` writes over the file in place. `auto` may rename the original to a backup and write a new file,
---   and it first writes a `4913` test file in the note's folder; Obsidian and Sync see both as vault changes.
---@param vault? string defaults to M.vault
function M.setup_buffers(vault)
  local pattern = (vault or M.vault) .. "/*.md"
  local group = vim.api.nvim_create_augroup("user_notes_vault", { clear = true })
  vim.api.nvim_create_autocmd("BufNewFile", {
    group = group,
    pattern = pattern,
    callback = function(ev)
      vim.bo[ev.buf].fileformat = "unix"
    end,
  })
  vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile" }, {
    group = group,
    pattern = pattern,
    callback = function(ev)
      vim.bo[ev.buf].backupcopy = "yes"
    end,
  })
end

return M
