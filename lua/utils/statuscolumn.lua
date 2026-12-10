-- The status column, in place of Snacks': [debugger][sign][number][fold or git], each slot 2 cells. Snacks' had one
-- slot per side, so a breakpoint and a diagnostic on the same line fought over it and only one showed; the debugger
-- (breakpoints, the stopped arrow) now has a slot of its own. A click left of the number toggles a breakpoint
-- (Utils.dap.column_click), anywhere else in the column moves to the line. Terminal only (lua/user/options.lua).

---@class utils.statuscolumn
local M = {}

---@alias utils.statuscolumn.Kind "dap"|"git"|"sign"|"mark"

---@class utils.statuscolumn.Sign
---@field text string
---@field hl? string
---@field priority integer
---@field kind utils.statuscolumn.Kind

-- Sign names (or highlight groups) by kind; anything else is a plain sign (diagnostics and the like).
M.patterns = {
  dap = { "^Dap" },
  git = { "GitSign", "MiniDiffSign" },
}

--- The kind of a sign, from its name or highlight group.
---@param name string
---@return utils.statuscolumn.Kind
function M.kind(name)
  for kind, patterns in pairs(M.patterns) do
    for _, pattern in ipairs(patterns) do
      if name:find(pattern) then
        return kind --[[@as utils.statuscolumn.Kind]]
      end
    end
  end
  return "sign"
end

-- Signs and marks by buffer, then line: read once per redraw for the whole buffer (the column is drawn once per
-- visible line), and dropped after it.
---@type table<integer, table<integer, utils.statuscolumn.Sign[]>>
local cache = {}
local clear_scheduled = false

--- The buffer's signs and letter marks by line.
---@param buf integer
---@return table<integer, utils.statuscolumn.Sign[]>
function M.buf_signs(buf)
  if cache[buf] then
    return cache[buf]
  end
  local by_line = {} ---@type table<integer, utils.statuscolumn.Sign[]>
  local function add(lnum, sign)
    by_line[lnum] = by_line[lnum] or {}
    table.insert(by_line[lnum], sign)
  end
  -- Signs placed with sign_place (nvim-dap's) are extmarks too, with a sign_name.
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true, type = "sign" })) do
    local d = mark[4]
    if d.sign_text then
      add(mark[2] + 1, {
        text = d.sign_text,
        hl = d.sign_hl_group,
        priority = d.priority or 0,
        kind = M.kind(d.sign_name or d.sign_hl_group or ""),
      })
    end
  end
  local marks = vim.fn.getmarklist(buf)
  vim.list_extend(marks, vim.fn.getmarklist())
  for _, mark in ipairs(marks) do
    if mark.pos[1] == buf and mark.mark:match("^'[a-zA-Z]$") then
      -- Above every sign in its slot, as Snacks' left = { "mark", "sign" }.
      add(mark.pos[2], { text = mark.mark:sub(2), hl = "StatusColumnMark", priority = math.huge, kind = "mark" })
    end
  end
  cache[buf] = by_line
  if not clear_scheduled then
    clear_scheduled = true
    vim.schedule(function()
      cache = {}
      clear_scheduled = false
    end)
  end
  return by_line
end

--- The highest-priority sign of `kinds` on the line, or nil.
---@param signs utils.statuscolumn.Sign[]
---@param kinds table<utils.statuscolumn.Kind, true>
---@return utils.statuscolumn.Sign?
local function top(signs, kinds)
  local best
  for _, sign in ipairs(signs) do
    if kinds[sign.kind] and (not best or sign.priority > best.priority) then
      best = sign
    end
  end
  return best
end

--- A 2-cell slot: the text cut or padded to 2 cells, in its highlight.
---@param text? string
---@param hl? string
---@return string
function M.slot(text, hl)
  text = vim.fn.strcharpart(text or "", 0, 2)
  text = text .. string.rep(" ", 2 - vim.fn.strdisplaywidth(text))
  return hl and ("%#" .. hl .. "#" .. text .. "%*") or text
end

--- The fold icon for the line: closed fold, or the start of an open one. Run in the window (folds are per window).
--- A start is a rise in level, or Treesitter's ">" (its foldexpr marks every start, so two folds back to back at the
--- same level still show two icons; it returns "0" in a buffer without Treesitter folds).
---@param lnum integer
---@return string? text, string? hl
function M.fold(lnum)
  local fill = vim.opt.fillchars:get()
  if vim.fn.foldclosed(lnum) == lnum then
    return fill.foldclose, "Folded"
  end
  local level = vim.fn.foldlevel(lnum)
  if level == 0 then
    return nil
  end
  local start = level > vim.fn.foldlevel(lnum - 1)
    or (vim.wo.foldmethod == "expr" and tostring(vim.treesitter.foldexpr(lnum)):sub(1, 1) == ">")
  if start then
    return fill.foldopen, nil
  end
end

--- The column for v:lnum in g:statusline_winid: 'statuscolumn' is "%!v:lua.Utils.statuscolumn.get()".
---@return string
function M.get()
  local win = vim.g.statusline_winid
  local buf = vim.api.nvim_win_get_buf(win)
  local wo = vim.wo[win]
  local lnum, virtnum = vim.v.lnum, vim.v.virtnum
  local signs = wo.signcolumn ~= "no"
  if not (signs or wo.number or wo.relativenumber) then
    return ""
  end

  local dap, left, number, right = M.slot(), M.slot(), "", M.slot()
  -- Wrapped and virtual lines get blank slots and no number.
  if virtnum == 0 then
    if signs then
      local line = M.buf_signs(buf)[lnum] or {}
      local d = top(line, { dap = true })
      local s = top(line, { mark = true, sign = true })
      dap = d and M.slot(d.text, d.hl) or dap
      left = s and M.slot(s.text, s.hl) or left
      local text, hl = vim.api.nvim_win_call(win, function()
        return M.fold(lnum)
      end)
      if text then
        right = M.slot(text, hl)
      else
        local g = top(line, { git = true })
        right = g and M.slot(g.text, g.hl) or right
      end
    end
    if wo.number or wo.relativenumber then
      local num = (wo.relativenumber and not (wo.number and vim.v.relnum == 0)) and vim.v.relnum or lnum
      number = "%=" .. num .. " "
    end
  end
  return "%@v:lua.Utils.statuscolumn.click@" .. dap .. left .. number .. right .. "%T"
end

--- The column's click function: Utils.dap.column_click (left of the number toggles a breakpoint).
---@param minwid integer
---@param clicks integer
---@param button string
---@param mods string
function M.click(minwid, clicks, button, mods)
  Utils.dap.column_click(minwid, clicks, button, mods)
end

--- Sets the column for every window, with its highlight (again after a colour scheme, which clears it).
function M.setup()
  local function set_hl()
    vim.api.nvim_set_hl(0, "StatusColumnMark", { default = true, link = "DiagnosticHint" })
  end
  set_hl()
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("barnt/statuscolumn", { clear = true }),
    desc = "Status column mark colour",
    callback = set_hl,
  })
  vim.o.statuscolumn = "%!v:lua.Utils.statuscolumn.get()"
end

return M
