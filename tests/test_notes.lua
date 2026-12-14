-- The vault helpers for obsidian.nvim (lua/utils/notes.lua), against a vault folder under .tests. obsidian.nvim itself
-- isn't loaded: the buffer settings must hold before it loads, and the tests download no plugins.
local H = dofile("tests/helpers.lua")
local notes = require("utils.notes")

local eq = MiniTest.expect.equality

local vault = H.root .. "/.tests/notes/vault"
local outside = H.root .. "/.tests/notes/outside"

---@param path string
---@param bytes string
local function write(path, bytes)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local f = assert(io.open(path, "wb"))
  f:write(bytes)
  f:close()
end

---@param path string
---@return string
local function read(path)
  local f = assert(io.open(path, "rb"))
  local bytes = f:read("a")
  f:close()
  return bytes
end

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      vim.fn.delete(H.root .. "/.tests/notes", "rf")
      vim.fn.mkdir(vault, "p")
      vim.fn.mkdir(outside, "p")
      -- As lua/user/options.lua sets it: with the default ".", the backup lands beside the note.
      vim.o.backupdir = H.root .. "/.tests/notes/backup//"
      notes.setup_buffers(vault)
    end,
    post_case = function()
      vim.cmd("silent! %bwipeout!")
      pcall(vim.api.nvim_del_augroup_by_name, "user_notes_vault")
    end,
  },
}

T["note_id keeps the title as typed"] = function()
  eq(notes.note_id("2026-12-13 Sprint planning"), "2026-12-13 Sprint planning")
end

T["note_id drops the characters Obsidian refuses"] = function()
  eq(notes.note_id('A/B: C*D? "E" <F> G|H #I ^J [K]'), "AB CD E F GH I J K")
end

T["note_id falls back to a time stamp"] = function()
  eq(notes.note_id(nil):match("^%d+$") ~= nil, true)
  eq(notes.note_id(" ?: "):match("^%d+$") ~= nil, true)
end

T["has_vault"] = function()
  eq(notes.has_vault(vault), true)
  eq(notes.has_vault(vault .. "-missing"), false)
end

T["a new note in a subfolder is written with LF"] = function()
  local path = vault .. "/Daily/2026-12-13.md"
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.cmd.edit(path)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# 2026-12-13", "", "- [ ] task" })
  vim.cmd("silent write")
  eq(read(path), "# 2026-12-13\n\n- [ ] task\n")
end

T["a new file outside the vault keeps the Windows default"] = function()
  local path = outside .. "/note.md"
  vim.cmd.edit(path)
  eq(vim.bo.fileformat, vim.o.fileformat)
  eq(vim.bo.backupcopy, "")
end

T["an existing note is written in place, with nothing beside it"] = function()
  local path = vault .. "/Work/note.md"
  write(path, "a\n")
  local before = vim.uv.fs_stat(path).ino
  vim.cmd.edit(path)
  eq(vim.bo.backupcopy, "yes")
  -- Lists the folder while the write is in progress: a rename-and-write leaves `note.md~` or `4913` there.
  local seen
  vim.api.nvim_create_autocmd("BufWritePost", {
    buffer = 0,
    once = true,
    callback = function()
      seen = vim.fn.readdir(vim.fs.dirname(path))
    end,
  })
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "b" })
  vim.cmd("silent write")
  eq(read(path), "b\n")
  eq(seen, { "note.md" })
  eq(vim.fn.readdir(vim.fs.dirname(path)), { "note.md" })
  eq(vim.uv.fs_stat(path).ino, before)
end

T["the config keeps backups out of the file's folder"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local dirs = vim.split(child.lua_get("vim.o.backupdir"), ",")
  eq(#dirs, 1)
  eq(vim.endswith(dirs[1], "/backup//"), true)
  child.stop()
end

return T
