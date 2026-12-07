-- Notepad++ line numbers for log files. Support techs read customers' logs in Notepad++ and pass on its line numbers.
-- Notepad++ ends a line at every CRLF, LF or lone CR; Neovim reads a file with one line ending, so a lone CR inside a
-- line (the flagship application writes them into its logs) is a character to it, and every one puts Neovim's line
-- numbers one behind. This maps between the two without changing the buffer: the statusline shows the cursor's
-- Notepad++ line, and :NppLine {n} jumps to one.
--
-- Logs run to several GB, so the lone CRs are found by rg in the file on disk, in the background, once per read: a
-- sorted list of the lines that hold one. Neovim never scans the text.

---@class utils.npp
local M = {}

---@class utils.npp.Index
---@field state "building"|"ready"|"failed"
---@field lines integer[] Neovim line of each lone CR, one entry per CR, sorted

---@type table<integer, utils.npp.Index>
M.indexes = {}

--- rg's arguments: a CR not followed by LF (a lookahead, so PCRE2), one output line "<line>:" per match. --text
--- because logs can hold binary bytes (raw TCP data), which would otherwise stop rg at the first one.
M.rg_args = { "--no-config", "--pcre2", "--multiline", "--text", "--only-matching", "--line-number", "--no-filename" }

--- Builds the index of a buffer from its file, in the background; `on_done` runs on the main loop when it's ready.
---@param buf integer
---@param on_done? fun(index: utils.npp.Index)
function M.build(buf, on_done)
  local path = vim.api.nvim_buf_get_name(buf)
  ---@type utils.npp.Index
  local index = { state = "building", lines = {} }
  M.indexes[buf] = index
  local rest = ""
  -- Called on rg's output pipe: plain Lua only, no API calls. Output comes in chunks that can split a line.
  local function on_stdout(_, data)
    if not data then
      return
    end
    rest = rest .. data
    local last = 1
    for lnum, stop in rest:gmatch("(%d+):[^\n]*\n()") do
      table.insert(index.lines, tonumber(lnum))
      last = stop
    end
    rest = rest:sub(last)
  end
  local cmd = vim.list_extend({ "rg" }, M.rg_args)
  local ok, err = pcall(vim.system, vim.list_extend(cmd, { "\\r(?!\\n)", path }), {
    stdout = on_stdout,
    text = false,
  }, function(result)
    vim.schedule(function()
      -- rg exits 1 when nothing matches: a log without lone CRs, whose lines already agree.
      if result.code == 0 or result.code == 1 then
        index.state = "ready"
      else
        index.state = "failed"
        index.lines = {}
        vim.notify("NppLine: rg failed: " .. vim.trim(result.stderr or ""), vim.log.levels.WARN)
      end
      vim.cmd.redrawstatus()
      if on_done then
        on_done(index)
      end
    end)
  end)
  if not ok then
    -- vim.system throws when it can't start rg, usually because rg isn't installed.
    index.state = "failed"
    vim.notify("NppLine: can't run rg: " .. tostring(err), vim.log.levels.WARN)
  end
end

--- The buffer's index when it's ready and the buffer still matches the file it came from. 'modified' says that, not
--- b:changedtick: plugins bump the tick after a read without changing the text. A :w rebuilds the index (setup).
---@param buf integer
---@return utils.npp.Index?
function M.ready(buf)
  local index = M.indexes[buf]
  if index and index.state == "ready" and not vim.bo[buf].modified then
    return index
  end
end

--- How many lone CRs lie on lines before `lnum`: the first position in the sorted list at or after it.
---@param index utils.npp.Index
---@param lnum integer
---@return integer
local function before(index, lnum)
  local lo, hi = 1, #index.lines + 1
  while lo < hi do
    local mid = math.floor((lo + hi) / 2)
    if index.lines[mid] < lnum then
      lo = mid + 1
    else
      hi = mid
    end
  end
  return lo - 1
end

--- 0-based byte columns of the lone CRs in a buffer line. With 'fileformat' unix (a file with some LF-only lines), a
--- CRLF leaves its CR at the end of the line: that one ends the line in Notepad++ too, so it isn't lone.
---@param buf integer
---@param lnum integer
---@return integer[]
local function lone_cols(buf, lnum)
  local line = vim.api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1] or ""
  local limit = #line
  if vim.bo[buf].fileformat == "unix" and line:sub(-1) == "\r" then
    limit = limit - 1
  end
  local cols, from = {}, 1
  while true do
    local at = line:find("\r", from, true)
    if not at or at > limit then
      break
    end
    table.insert(cols, at - 1)
    from = at + 1
  end
  return cols
end

--- The Notepad++ line of a buffer position (1-based line, 0-based byte column), or nil while there's no ready index.
---@param buf integer
---@param lnum integer
---@param col integer
---@return integer?
function M.npp_line(buf, lnum, col)
  local index = M.ready(buf)
  if not index then
    return nil
  end
  local n = lnum + before(index, lnum)
  for _, c in ipairs(lone_cols(buf, lnum)) do
    if c < col then
      n = n + 1
    end
  end
  return n
end

--- Where Notepad++ line `n` starts in the buffer: (1-based line, 0-based byte column), or nil without a ready index.
--- Line l starts Notepad++ line l + before(l), which grows with l, so the line is found by a binary search; the rest
--- is how many lone CRs into that line Notepad++ line `n` begins.
---@param buf integer
---@param n integer
---@return integer?, integer?
function M.position(buf, n)
  local index = M.ready(buf)
  if not index then
    return nil
  end
  local last = vim.api.nvim_buf_line_count(buf)
  local lo, hi = 1, last
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if mid + before(index, mid) <= n then
      lo = mid
    else
      hi = mid - 1
    end
  end
  local into = n - (lo + before(index, lo))
  if into <= 0 then
    return lo, 0
  end
  local cols = lone_cols(buf, lo)
  local col = cols[math.min(into, #cols)]
  return lo, col and col + 1 or 0
end

--- :NppLine {n}: jumps to Notepad++ line n (in the jumplist, so <C-o> comes back); without n, shows the cursor's.
---@param arg string
function M.command(arg)
  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].modified then
    vim.notify("NppLine: the buffer has unsaved changes; Notepad++ lines come from the file", vim.log.levels.WARN)
    return
  end
  local index = M.indexes[buf]
  if not index then
    -- Not a .log: index it now, then run the command.
    M.build(buf, function()
      M.command(arg)
    end)
    return
  end
  if index.state == "building" then
    vim.notify("NppLine: still indexing this file")
    return
  elseif index.state == "failed" then
    -- build() has said why.
    return
  end
  if arg == "" then
    local cursor = vim.api.nvim_win_get_cursor(0)
    vim.notify("Notepad++ line " .. tostring(M.npp_line(buf, cursor[1], cursor[2])))
    return
  end
  local n = tonumber(arg)
  local lnum, col = M.position(buf, n or 0)
  if not n or not lnum then
    vim.notify("NppLine: expected a line number", vim.log.levels.WARN)
    return
  end
  vim.cmd("normal! m'")
  vim.api.nvim_win_set_cursor(0, { lnum, col })
end

--- The statusline item: the cursor's Notepad++ line, only in a buffer whose lines differ from Notepad++'s.
---@return string?
function M.status()
  local buf = vim.api.nvim_get_current_buf()
  local index = M.indexes[buf]
  if not index then
    return nil
  end
  if index.state == "building" then
    return "Npp \u{2026}"
  end
  if #index.lines == 0 or not M.ready(buf) then
    return nil
  end
  local cursor = vim.api.nvim_win_get_cursor(0)
  return "Npp " .. M.npp_line(buf, cursor[1], cursor[2])
end

--- Keys for jumping to a Notepad++ line, in a log's buffer only: `{count}gL` as `{count}G` is for Neovim's lines
--- (no count: show the cursor's), and <leader>j asking for the number.
---@param buf integer
function M.keymaps(buf)
  vim.keymap.set("n", "gL", function()
    M.command(vim.v.count > 0 and tostring(vim.v.count) or "")
  end, { buffer = buf, desc = "Go to Notepad++ Line (count)" })
  vim.keymap.set("n", "<leader>j", function()
    vim.ui.input({ prompt = "Notepad++ line: " }, function(input)
      if input and vim.trim(input) ~= "" then
        M.command(vim.trim(input))
      end
    end)
  end, { buffer = buf, desc = "Jump to Notepad++ Line" })
end

--- Indexes each .log file on read (and again on write) and maps its keys, forgets a wiped buffer's index, and
--- defines :NppLine. Only .log files: they are what support reads in Notepad++.
function M.setup()
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = vim.api.nvim_create_augroup("barnt/npp_lines", { clear = true }),
    pattern = "*.log",
    desc = "Index lone CRs for Notepad++ line numbers",
    callback = function(ev)
      M.build(ev.buf)
      M.keymaps(ev.buf)
    end,
  })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = "barnt/npp_lines",
    desc = "Re-index a written file that was indexed",
    callback = function(ev)
      if M.indexes[ev.buf] then
        M.build(ev.buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = "barnt/npp_lines",
    callback = function(ev)
      M.indexes[ev.buf] = nil
    end,
  })
  vim.api.nvim_create_user_command("NppLine", function(opts)
    M.command(vim.trim(opts.args))
  end, { nargs = "?", desc = "Jump to a Notepad++ line number (lone CRs count as line ends), or show the cursor's" })
end

return M
