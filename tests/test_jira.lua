-- Issue keys linked on InsertLeave (lua/utils/jira.lua and the autocmds in lua/user/autocmds.lua). Every case names
-- its own settings file, so a real jira.local.json is never read.
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality

local dir = H.root .. "/.tests/jira"
local settings = dir .. "/jira.json"
local child = MiniTest.new_child_neovim()

--- `[KEY](url)` as the module writes it.
local function link(key)
  return ("[%s](https://jira.example.com/browse/%s)"):format(key, key)
end

--- Records each `vim.notify` in the child: snacks takes it over, so `:messages` doesn't get it.
local function record_notes()
  child.lua([[
    _G.notes = {}
    vim.notify = function(msg)
      table.insert(_G.notes, msg)
    end
  ]])
end

local function lines()
  return child.api.nvim_buf_get_lines(0, 0, -1, false)
end

---@param set string[]
local function set_lines(set)
  child.api.nvim_buf_set_lines(0, 0, -1, false, set)
end

--- Links every line of a buffer holding `text`, and returns the result.
---@param text string[]
local function linked(text)
  set_lines(text)
  child.lua("Utils.jira.link(0, 1, vim.api.nvim_buf_line_count(0))")
  return lines()
end

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      vim.fn.mkdir(dir, "p")
      -- The trailing slash is one the module drops.
      vim.fn.writefile({ '{ "base_url": "https://jira.example.com/", "projects": ["BUG", "OPS"] }' }, settings)
      H.start(child)
      child.g.jira_config = settings
      child.cmd("edit " .. dir .. "/note.md")
    end,
    post_once = child.stop,
  },
}

T["links keys of the listed projects only"] = function()
  eq(linked { "BUG-1 and OPS-22, not ABC-3 or bug-4" }, {
    link("BUG-1") .. " and " .. link("OPS-22") .. ", not ABC-3 or bug-4",
  })
end

T["links keys next to punctuation, in headings, lists and tables"] = function()
  eq(linked { "# BUG-1", "- [ ] BUG-2: (BUG-3).", "", "| BUG-4 |", "|---|" }, {
    "# " .. link("BUG-1"),
    "- [ ] " .. link("BUG-2") .. ": (" .. link("BUG-3") .. ").",
    "",
    "| " .. link("BUG-4") .. " |",
    "|---|",
  })
end

T["leaves code, links, URLs, HTML and frontmatter"] = function()
  local text = {
    "---",
    "ticket: BUG-1",
    "---",
    "`BUG-2` and > quoted `BUG-3`",
    "",
    "```lua",
    "-- BUG-4",
    "```",
    "",
    "    BUG-5",
    "",
    "[BUG-6](u) [about BUG-7](u) ![BUG-8](u) [[BUG-9]] [see BUG-10][r]",
    "<https://x.test/BUG-11> https://x.test/?k=BUG-12 www.x.test/a,BUG-13",
    'a <span title="BUG-14">',
    "",
    "[r]: https://x.test/BUG-15",
    "",
    "<!-- BUG-16 -->",
    "",
    "| `BUG-17` |",
    "|---|",
  }
  eq(linked(text), text)
end

T["leaves a key that is part of a word or a path"] = function()
  local text = { "ABUG-1 BUG-1a BUG-1_x BUG-1-fix feature/BUG-1 BUG-1/a a\\BUG-1 BUG-1.txt" }
  eq(linked(text), text)
end

T["InsertLeave links what was typed, and nothing else"] = function()
  set_lines { "BUG-1 was here", "" }
  child.api.nvim_win_set_cursor(0, { 2, 0 })
  child.type_keys("i", "fix BUG-2", "<Esc>")
  eq(lines(), { "BUG-1 was here", "fix " .. link("BUG-2") })
  -- The cursor stays on the key's last digit.
  eq(child.api.nvim_win_get_cursor(0), { 2, 9 })
end

T["one undo removes the links and keeps the typing"] = function()
  child.type_keys("i", "BUG-1", "<CR>", "OPS-2", "<Esc>")
  eq(lines(), { link("BUG-1"), link("OPS-2") })
  child.type_keys("u")
  eq(lines(), { "BUG-1", "OPS-2" })
end

T["an insert that types nothing links nothing"] = function()
  child.type_keys("i", "BUG-1", "<Esc>", "u")
  eq(lines(), { "BUG-1" })
  child.type_keys("i", "<Esc>")
  eq(lines(), { "BUG-1" })
end

T["a second insert on the line doesn't link again"] = function()
  child.type_keys("i", "BUG-1", "<Esc>", "A", " done", "<Esc>")
  eq(lines(), { link("BUG-1") .. " done" })
end

T["other filetypes are left alone"] = function()
  child.cmd("edit " .. dir .. "/note.txt")
  child.type_keys("i", "BUG-1", "<Esc>")
  eq(lines(), { "BUG-1" })
end

T["links in the Obsidian host, in a note as its plugin sets it up"] = function()
  H.start(child, { obsidian = true })
  child.g.jira_config = settings
  child.cmd("edit " .. dir .. "/note.md")
  child.bo.buftype = "acwrite"
  child.type_keys("i", "BUG-1", "<Esc>")
  eq(lines(), { link("BUG-1") })
end

T["nothing happens without a settings file"] = function()
  record_notes()
  child.g.jira_config = dir .. "/missing.json"
  child.type_keys("i", "BUG-1", "<Esc>")
  eq(lines(), { "BUG-1" })
  eq(child.lua_get("_G.notes"), {})
end

T["a bad settings file warns"] = function()
  record_notes()
  vim.fn.writefile({ "{ nope" }, settings)
  child.type_keys("i", "BUG-1", "<Esc>")
  eq(lines(), { "BUG-1" })
  eq(child.lua_get("_G.notes[1]"):find("Jira links") ~= nil, true)
end

return T
