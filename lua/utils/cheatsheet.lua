-- The keymap cheat sheet on <leader>sk: a float of cards, one per which-key group, read live from the mappings.
-- The pure parts (collect, group, filter, layout) take tables and return tables, so the tests check them without a
-- window; open, close and toggle draw them.

---@class utils.cheatsheet
local M = {}

---@class CheatsheetRow
---@field key string as which-key writes it: <leader>ff, <C-h>
---@field desc string
---@field modes string[] the modes other than normal it is mapped in, as tags: x, o, i, t, c
---@field buffer boolean mapped in the current buffer only

---@class CheatsheetCard
---@field title string
---@field rows CheatsheetRow[]

---@class CheatsheetPlacement
---@field card integer index into the cards
---@field col integer 1-based column
---@field row integer 0-based line in that column where the card starts

-- The modes read, in tag order. Visual is "x", not "v": "v" also lists select-mode mappings.
M.modes = { "n", "x", "o", "i", "t", "c" }

M.card_width = 48
M.gap = 2
-- A key longer than this is cut, so the description keeps about 30 columns.
local key_max = 14

-- The header colours, taken in turn from the theme's groups so the cards follow the colour scheme.
local header_groups = { "Function", "String", "Type", "Constant", "Keyword", "Special" }

--- `key` with a leading leader written as <leader> (or <localleader>), and <C-H> as <C-h>, the way which-key and
--- the config's specs write keys.
---@param key string keytrans() notation
---@param opts { leader?: string, localleader?: string } keytrans() of each leader
---@return string
local function which_key_notation(key, opts)
  for _, l in ipairs { { opts.leader, "<leader>" }, { opts.localleader, "<localleader>" } } do
    if l[1] and l[1] ~= "" and key:sub(1, #l[1]) == l[1] then
      key = l[2] .. key:sub(#l[1] + 1)
      break
    end
  end
  return (key:gsub("<C%-(%u)>", function(c)
    return "<C-" .. c:lower() .. ">"
  end))
end

--- Mappings in, rows out. A mapping with no description, or a <Plug> or <SNR> one, is left out. A key mapped with
--- the same description in several modes is one row. A global mapping hidden by a buffer mapping of the same lhs in
--- the same mode is left out, since in this buffer the key does what the buffer's mapping says.
---@param maps { mode: string, lhs: string, lhsraw?: string, desc?: string, buffer?: integer }[] nvim_get_keymap()'s entries, `mode` set to the mode they were read for, `buffer` non-zero for buffer mappings
---@param opts? { leader?: string, localleader?: string } keytrans() of each leader
---@return CheatsheetRow[]
function M.collect(maps, opts)
  opts = opts or {}
  local hidden = {}
  for _, m in ipairs(maps) do
    if (m.buffer or 0) ~= 0 then
      hidden[m.mode .. "\0" .. m.lhs] = true
    end
  end
  local rows, by_id = {}, {}
  for _, m in ipairs(maps) do
    local buffer = (m.buffer or 0) ~= 0
    local skip = not m.desc
      or m.desc == ""
      or m.lhs:find("<Plug>", 1, true)
      or m.lhs:find("<SNR>", 1, true)
      or (not buffer and hidden[m.mode .. "\0" .. m.lhs])
    if not skip then
      local key = which_key_notation(vim.fn.keytrans(m.lhsraw or m.lhs), opts)
      local id = table.concat({ buffer and "b" or "g", key, m.desc }, "\0")
      local row = by_id[id]
      if not row then
        row = { key = key, desc = m.desc, modes = {}, buffer = buffer }
        by_id[id] = row
        table.insert(rows, row)
      end
      if m.mode ~= "n" and not vim.tbl_contains(row.modes, m.mode) then
        table.insert(row.modes, m.mode)
      end
    end
  end
  local order = {}
  for i, mode in ipairs(M.modes) do
    order[mode] = i
  end
  for _, row in ipairs(rows) do
    table.sort(row.modes, function(a, b)
      return (order[a] or 99) < (order[b] or 99)
    end)
  end
  return rows
end

--- Sorts rows by key, ignoring case, so <leader>b and <leader>B sit together, the lower-case one first.
---@param rows CheatsheetRow[]
local function sort_rows(rows)
  table.sort(rows, function(a, b)
    local la, lb = a.key:lower(), b.key:lower()
    if la ~= lb then
      return la < lb
    end
    -- Lower case is the larger byte, so > puts it first.
    return a.key > b.key
  end)
end

--- Rows into cards: "This buffer" first with the buffer's own keys, then a card per group in the groups' order,
--- each key on the longest group prefix it starts with, then "Other". Empty cards are left out.
---@param rows CheatsheetRow[]
---@param groups { [1]: string, group: string }[] Utils.ui.key_groups
---@return CheatsheetCard[]
function M.group(rows, groups)
  local buffer = { title = "This buffer", rows = {} }
  local other = { title = "Other", rows = {} }
  local cards = {}
  for i, g in ipairs(groups) do
    cards[i] = { title = g.group, rows = {} }
  end
  for _, row in ipairs(rows) do
    if row.buffer then
      table.insert(buffer.rows, row)
    else
      local best, best_len = nil, 0
      for i, g in ipairs(groups) do
        local prefix = g[1]
        if #prefix > best_len and row.key:sub(1, #prefix) == prefix then
          best, best_len = i, #prefix
        end
      end
      table.insert(best and cards[best].rows or other.rows, row)
    end
  end
  local out = {}
  for _, card in ipairs(vim.list_extend(vim.list_extend({ buffer }, cards), { other })) do
    if #card.rows > 0 then
      sort_rows(card.rows)
      table.insert(out, card)
    end
  end
  return out
end

--- The cards with only the rows whose key or description contains `text`, ignoring case. A card left empty is
--- dropped; an empty or nil `text` keeps everything.
---@param cards CheatsheetCard[]
---@param text? string
---@return CheatsheetCard[]
function M.filter(cards, text)
  if not text or text == "" then
    return cards
  end
  local needle = text:lower()
  local out = {}
  for _, card in ipairs(cards) do
    local rows = vim.tbl_filter(function(row)
      return row.key:lower():find(needle, 1, true) ~= nil or row.desc:lower():find(needle, 1, true) ~= nil
    end, card.rows)
    if #rows > 0 then
      table.insert(out, { title = card.title, rows = rows })
    end
  end
  return out
end

--- A card's height in lines: its header, its rows, and one blank line under it.
---@param card CheatsheetCard
---@return integer
function M.height(card)
  return 1 + #card.rows + 1
end

--- Where each card goes in `width` columns of screen: as many card columns as fit, each card into the shortest
--- column so far (the leftmost on a tie), in card order, so the columns stay even. Like the statusline's fit, this
--- takes sizes and returns positions, and draws nothing.
---@param cards CheatsheetCard[]
---@param width integer
---@param opts? { card_width?: integer, gap?: integer }
---@return CheatsheetPlacement[] placements, integer columns, integer height
function M.layout(cards, width, opts)
  opts = opts or {}
  local cw, gap = opts.card_width or M.card_width, opts.gap or M.gap
  local columns = math.max(1, math.floor((width + gap) / (cw + gap)))
  local heights = {}
  for c = 1, columns do
    heights[c] = 0
  end
  local placements = {}
  for i, card in ipairs(cards) do
    local col = 1
    for c = 2, columns do
      if heights[c] < heights[col] then
        col = c
      end
    end
    table.insert(placements, { card = i, col = col, row = heights[col] })
    heights[col] = heights[col] + M.height(card)
  end
  return placements, columns, math.max(unpack(heights))
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ Drawing                                                 │
-- ╰─────────────────────────────────────────────────────────╯

---@alias CheatsheetSegment { [1]: string, [2]?: string } text and highlight group

--- `text` cut to `width` display columns, ending in … when cut.
---@param text string
---@param width integer
---@return string
local function truncate(text, width)
  if vim.fn.strdisplaywidth(text) <= width then
    return text
  end
  local chars = vim.fn.strchars(text)
  while chars > 0 do
    chars = chars - 1
    local cut = vim.fn.strcharpart(text, 0, chars)
    if vim.fn.strdisplaywidth(cut) + 1 <= width then
      return cut .. "…"
    end
  end
  return "…"
end

--- `text` padded with spaces to `width` display columns.
---@param text string
---@param width integer
---@return string
local function pad(text, width)
  return text .. string.rep(" ", math.max(0, width - vim.fn.strdisplaywidth(text)))
end

--- A card as lines of segments, each line exactly `width` columns wide. The key column is as wide as the card's
--- longest key, up to key_max; the description takes the rest, less the mode tags at the right.
---@param card CheatsheetCard
---@param index integer the card's place, for its header colour
---@param width integer
---@return CheatsheetSegment[][]
local function render_card(card, index, width)
  local header = "CheatsheetHeader" .. ((index - 1) % #header_groups + 1)
  local lines = { { { pad(" " .. truncate(card.title, width - 2), width), header } } }
  local key_width = 0
  for _, row in ipairs(card.rows) do
    key_width = math.max(key_width, vim.fn.strdisplaywidth(row.key))
  end
  key_width = math.min(key_width, key_max)
  for _, row in ipairs(card.rows) do
    local tag = #row.modes > 0 and table.concat(row.modes) or ""
    local tag_width = #tag > 0 and #tag + 1 or 0
    local desc_width = width - 1 - key_width - 2 - tag_width - 1
    table.insert(lines, {
      { " " },
      { pad(truncate(row.key, key_width), key_width), "CheatsheetKey" },
      { "  " },
      { pad(truncate(row.desc, desc_width), desc_width), "CheatsheetDesc" },
      { #tag > 0 and (" " .. tag) or "", "CheatsheetMode" },
      { " " },
    })
  end
  table.insert(lines, { { string.rep(" ", width) } })
  return lines
end

--- The buffer's text and highlights for the cards laid out in `width` columns.
---@param cards CheatsheetCard[]
---@param width integer
---@return string[] lines, { line: integer, col: integer, end_col: integer, hl: string }[] marks
local function render(cards, width)
  if #cards == 0 then
    return { "", "  No keymaps match. / filters again; an empty filter shows them all." }, {}
  end
  local cw, gap = M.card_width, M.gap
  local placements, columns, height = M.layout(cards, width, { card_width = cw, gap = gap })
  -- grid[col][line] = that column's segments on that line.
  local grid = {}
  for c = 1, columns do
    grid[c] = {}
  end
  for _, p in ipairs(placements) do
    for i, segments in ipairs(render_card(cards[p.card], p.card, cw)) do
      grid[p.col][p.row + i] = segments
    end
  end
  local lines, marks = {}, {}
  for l = 1, height do
    local parts, col = {}, 0
    for c = 1, columns do
      local segments = grid[c][l] or { { string.rep(" ", cw) } }
      if c < columns then
        segments = vim.list_extend(vim.list_slice(segments), { { string.rep(" ", gap) } })
      end
      for _, s in ipairs(segments) do
        if s[2] and s[1] ~= "" then
          table.insert(marks, { line = l - 1, col = col, end_col = col + #s[1], hl = s[2] })
        end
        table.insert(parts, s[1])
        col = col + #s[1]
      end
    end
    -- Not trimmed: a header band's trailing spaces are part of its colour, and the marks' columns count them.
    lines[l] = table.concat(parts)
  end
  return lines, marks
end

--- A highlight group's resolved colours, links followed.
---@param group string
---@return vim.api.keyset.get_hl_info
local function get_hl(group)
  return vim.api.nvim_get_hl(0, { name = group, link = false, create = false })
end

--- Defines the Cheatsheet* groups from the current theme: each header band is the background of one of the theme's
--- syntax colours, with the float's background as its text. Run on open and again on ColorScheme.
local function set_highlights()
  local bg = get_hl("NormalFloat").bg or get_hl("Normal").bg
  for i, group in ipairs(header_groups) do
    local color = get_hl(group).fg
    -- With no background (a transparent theme), reverse gives the same band from the terminal's own background.
    local opts = bg and { fg = bg, bg = color, bold = true } or { fg = color, reverse = true, bold = true }
    vim.api.nvim_set_hl(0, "CheatsheetHeader" .. i, opts)
  end
  vim.api.nvim_set_hl(0, "CheatsheetKey", { bold = true })
  vim.api.nvim_set_hl(0, "CheatsheetDesc", { link = "NormalFloat" })
  vim.api.nvim_set_hl(0, "CheatsheetMode", { link = "Comment" })
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ The float                                               │
-- ╰─────────────────────────────────────────────────────────╯

local ns = vim.api.nvim_create_namespace("barnt/cheatsheet")

---@class CheatsheetState
---@field win integer
---@field buf integer
---@field from integer the window it was opened from
---@field cards CheatsheetCard[]
---@field filter? string

---@type CheatsheetState?
local state

--- The float's size and place: 90% of the editor, centred.
---@return vim.api.keyset.win_config
local function win_config()
  local columns, lines = vim.o.columns, vim.o.lines - vim.o.cmdheight
  local width, height = math.floor(columns * 0.9), math.floor(lines * 0.9)
  return {
    relative = "editor",
    width = width,
    height = height,
    col = math.floor((columns - width) / 2),
    row = math.floor((lines - height) / 2),
  }
end

--- Lays the cards out again for the float's current width and filter.
local function redraw()
  if not state or not vim.api.nvim_win_is_valid(state.win) then
    return
  end
  local width = vim.api.nvim_win_get_width(state.win)
  local lines, marks = render(M.filter(state.cards, state.filter), width)
  local buf = state.buf
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, m.line, m.col, { end_col = m.end_col, hl_group = m.hl })
  end
  local title = state.filter and (" Keymaps: /%s "):format(state.filter) or " Keymaps "
  vim.api.nvim_win_set_config(state.win, { title = title, title_pos = "center" })
  vim.api.nvim_win_set_cursor(state.win, { 1, 0 })
end

--- The cards for buffer `buf`: every mode's global mappings and the buffer's own, grouped by Utils.ui.key_groups.
---@param buf integer
---@return CheatsheetCard[]
function M.cards(buf)
  local maps = {}
  for _, mode in ipairs(M.modes) do
    for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
      m.mode, m.buffer = mode, 0
      table.insert(maps, m)
    end
    for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, mode)) do
      m.mode, m.buffer = mode, buf
      table.insert(maps, m)
    end
  end
  local rows = M.collect(maps, {
    leader = vim.fn.keytrans(vim.g.mapleader or "\\"),
    localleader = vim.fn.keytrans(vim.g.maplocalleader or "\\"),
  })
  return M.group(rows, require("utils.ui").key_groups)
end

--- True while the cheat sheet is open.
---@return boolean
function M.is_open()
  return state ~= nil and vim.api.nvim_win_is_valid(state.win)
end

--- Closes the cheat sheet and returns to the window it was opened from.
function M.close()
  if not state then
    return
  end
  local s = state
  state = nil
  pcall(vim.api.nvim_del_augroup_by_name, "barnt/cheatsheet")
  if vim.api.nvim_win_is_valid(s.win) then
    vim.api.nvim_win_close(s.win, true)
  end
  if vim.api.nvim_win_is_valid(s.from) then
    vim.api.nvim_set_current_win(s.from)
  end
end

--- Opens the cheat sheet over the editor, with the keys of the current buffer.
function M.open()
  if M.is_open() then
    return
  end
  set_highlights()
  local from = vim.api.nvim_get_current_win()
  local cards = M.cards(vim.api.nvim_get_current_buf())
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "cheatsheet"
  local config = vim.tbl_extend("force", win_config(), {
    style = "minimal",
    border = "rounded",
    title = " Keymaps ",
    title_pos = "center",
  })
  local win = vim.api.nvim_open_win(buf, true, config)
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = false
  state = { win = win, buf = buf, from = from, cards = cards }

  local opts = { buffer = buf, nowait = true }
  vim.keymap.set("n", "q", M.close, vim.tbl_extend("force", opts, { desc = "Close the Cheat Sheet" }))
  vim.keymap.set("n", "<Esc>", M.close, vim.tbl_extend("force", opts, { desc = "Close the Cheat Sheet" }))
  vim.keymap.set("n", "/", function()
    vim.ui.input({ prompt = "Filter keymaps: ", default = state and state.filter or "" }, function(text)
      if state and text then
        state.filter = text ~= "" and text or nil
        redraw()
      end
    end)
  end, vim.tbl_extend("force", opts, { desc = "Filter the Cheat Sheet" }))

  local group = vim.api.nvim_create_augroup("barnt/cheatsheet", { clear = true })
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    desc = "Cheat sheet layout",
    callback = function()
      if M.is_open() then
        vim.api.nvim_win_set_config(state.win, win_config())
        redraw()
      end
    end,
  })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, desc = "Cheat sheet colors", callback = set_highlights })
  -- :q or a window command can close the float too; forget it then, so the next toggle opens it again.
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    pattern = tostring(win),
    callback = function()
      vim.schedule(M.close)
    end,
  })
  redraw()
end

--- Opens the cheat sheet, or closes it when it is open.
function M.toggle()
  if M.is_open() then
    M.close()
  else
    M.open()
  end
end

return M
