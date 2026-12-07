local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

--- Calls utils.cheatsheet's `name` in the child with `args`. Every value it returns is kept, as a list: lua_get
--- alone would keep only the first.
---@param name string
---@param args table
---@return any[]
local function call_all(name, args)
  return child.lua_get(("{ require('utils.cheatsheet').%s(...) }"):format(name), args)
end

--- The first value utils.cheatsheet's `name` returns in the child.
---@param name string
---@param args table
local function call(name, args)
  return call_all(name, args)[1]
end

---@param key string
---@param desc string
---@param opts? { modes?: string[], buffer?: boolean }
local function row(key, desc, opts)
  opts = opts or {}
  return { key = key, desc = desc, modes = opts.modes or {}, buffer = opts.buffer or false }
end

--- utils.cheatsheet.group(rows) with three groups. The groups are built in the child: a table that is both a list
--- and a map ({ "g", group = "Goto" }, Utils.ui.key_groups' form) can't be sent over RPC.
---@param rows CheatsheetRow[]
---@return CheatsheetCard[]
local function group(rows)
  return child.lua_get(
    [[require("utils.cheatsheet").group(..., {
      { "<leader>g", group = "Git" },
      { "<leader>gh", group = "Git Hunks" },
      { "g", group = "Goto" },
    })]],
    { rows }
  )
end

--- Each card's title and its rows' keys, so a failure shows the cards at a glance.
---@param cards CheatsheetCard[]
local function outline(cards)
  return vim.tbl_map(function(card)
    return { card.title, vim.tbl_map(function(r)
      return r.key
    end, card.rows) }
  end, cards)
end

T["collect"] = MiniTest.new_set()

T["collect"]["writes keys as which-key does and leaves out what has no description"] = function()
  local maps = {
    { mode = "n", lhs = " ff", lhsraw = " ff", desc = "Files" },
    { mode = "n", lhs = "<C-H>", lhsraw = "\8", desc = "Focus Left Window" },
    { mode = "n", lhs = "gx", lhsraw = "gx" },
    { mode = "n", lhs = "<Plug>(thing)", lhsraw = "<Plug>(thing)", desc = "Thing" },
  }
  eq(call("collect", { maps, { leader = "<Space>" } }), {
    row("<leader>ff", "Files"),
    row("<C-h>", "Focus Left Window"),
  })
end

T["collect"]["a key in two modes is one row with a tag; a buffer key hides the global one"] = function()
  local maps = {
    { mode = "n", lhs = "gc", lhsraw = "gc", desc = "Toggle comment" },
    { mode = "x", lhs = "gc", lhsraw = "gc", desc = "Toggle comment" },
    { mode = "n", lhs = "K", lhsraw = "K", desc = "Global hover" },
    { mode = "n", lhs = "K", lhsraw = "K", desc = "Hover", buffer = 3 },
  }
  eq(call("collect", { maps, {} }), {
    row("gc", "Toggle comment", { modes = { "x" } }),
    row("K", "Hover", { buffer = true }),
  })
end

T["group"] = MiniTest.new_set()

T["group"]["longest prefix wins, This buffer first, Other last"] = function()
  local rows = {
    row("<leader>gs", "Status"),
    row("<leader>ghs", "Stage Hunk"),
    row("gd", "Definition"),
    row("<C-h>", "Focus Left"),
    row("K", "Hover", { buffer = true }),
  }
  eq(outline(group(rows)), {
    { "This buffer", { "K" } },
    { "Git", { "<leader>gs" } },
    { "Git Hunks", { "<leader>ghs" } },
    { "Goto", { "gd" } },
    { "Other", { "<C-h>" } },
  })
end

T["group"]["rows sort by key and empty groups are left out"] = function()
  local rows = { row("gr", "References"), row("gD", "Declaration"), row("gd", "Definition") }
  eq(outline(group(rows)), { { "Goto", { "gd", "gD", "gr" } } })
end

T["filter"] = MiniTest.new_set()

T["filter"]["matches key or description ignoring case and drops empty cards"] = function()
  local cards = {
    { title = "Git", rows = { row("<leader>gs", "Status"), row("<leader>gb", "Blame") } },
    { title = "Goto", rows = { row("gd", "Definition") } },
  }
  eq(outline(call("filter", { cards, "STATUS" })), { { "Git", { "<leader>gs" } } })
  eq(outline(call("filter", { cards, "gd" })), { { "Goto", { "gd" } } })
  eq(outline(call("filter", { cards, "" })), outline(cards))
end

T["layout"] = MiniTest.new_set()

---@param n integer rows on the card
local function card(n)
  local rows = {}
  for i = 1, n do
    rows[i] = row("k" .. i, "d")
  end
  return { title = "c", rows = rows }
end

T["layout"]["the column count follows the width"] = function()
  local opts = { card_width = 10, gap = 2 }
  local cards = { card(1), card(1), card(1) }
  eq(call_all("layout", { cards, 9, opts })[2], 1)
  eq(call_all("layout", { cards, 22, opts })[2], 2)
  eq(call_all("layout", { cards, 33, opts })[2], 2)
  eq(call_all("layout", { cards, 34, opts })[2], 3)
end

T["layout"]["each card goes to the shortest column"] = function()
  -- Heights (header + rows + blank): 7, 3, 3, 3. Two columns: the tall card fills column 1, the rest stack in 2
  -- until it is no longer the shorter one.
  local placements = call("layout", { { card(5), card(1), card(1), card(1) }, 22, { card_width = 10, gap = 2 } })
  eq(
    vim.tbl_map(function(p)
      return { p.card, p.col, p.row }
    end, placements),
    { { 1, 1, 0 }, { 2, 2, 0 }, { 3, 2, 3 }, { 4, 2, 6 } }
  )
end

T["editor"] = MiniTest.new_set()

---@return integer floats the number of floating windows
local function floats()
  return child.lua_get([[#vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative ~= ""
  end, vim.api.nvim_list_wins())]])
end

T["editor"]["<leader>sk opens it, q closes it, <leader>sk toggles it"] = function()
  local from = child.api.nvim_get_current_win()
  child.type_keys(" sk")
  eq(floats(), 1)
  eq(child.bo.filetype, "cheatsheet")
  eq(child.lua_get("vim.api.nvim_win_get_config(0).title[1][1]"), " Keymaps ")
  -- Its own key is on the Search card.
  eq(child.fn.search([[<leader>sk\s\+Keymaps Cheat Sheet]], "n") > 0, true)
  child.type_keys("q")
  eq(floats(), 0)
  eq(child.api.nvim_get_current_win(), from)
  child.type_keys(" sk")
  eq(floats(), 1)
  child.type_keys(" sk")
  eq(floats(), 0)
  eq(child.api.nvim_get_current_win(), from)
end

T["editor"]["the key doesn't exist in VSNeo"] = function()
  H.start(child, { vsneo = true })
  eq(child.fn.maparg(" sk", "n"), "")
end

return T
