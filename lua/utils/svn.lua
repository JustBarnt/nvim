-- SVN signs for working copies at work: a mini.diff source (lua/plugins/git/svn.lua) whose reference text is the
-- file's BASE copy, the pristine text svn keeps under .svn. Reading it needs no server, so signs work offline. Git
-- files fail to attach here and stay with gitsigns.

---@class utils.svn
local M = {}

---@class utils.svn.Buf
---@field root? string the working copy root, set once `svn info` answered
---@field failed? boolean not in a working copy: never asked again until the buffer is unloaded
---@field blame? vim.async.Task BASE's blame by line (false when svn blame failed), asked once and shared
---@field blame_task? vim.async.Task the current-line blame being drawn
---@field tasks table<vim.async.Task, true> the buffer's running svn work, closed when it detaches

-- Buffers the source has tried. An entry stops mini.diff, which enables on every BufEnter, from running `svn info`
-- again for a file outside a working copy, as its Git source does.
---@type table<integer, utils.svn.Buf>
local bufs = {}

---@class utils.svn.Watch
---@field event uv.uv_fs_event_t
---@field timer uv.uv_timer_t
---@field bufs table<integer, true>

-- One .svn watcher per working copy, shared by its buffers.
---@type table<string, utils.svn.Watch>
local watches = {}

--- Runs svn with `args` in `cwd` and returns its exit code and output, on the main loop. Async: call it inside a
--- vim.async task, which waits here while svn runs; closing the task stops svn. Every svn call goes through here, so
--- tests can replace it. --non-interactive: a credential prompt would wait forever on a hidden stdin. text: \r\n
--- becomes \n.
---@async
---@param args string[]
---@param cwd string
---@return { code: integer, stdout: string }
function M.run(args, cwd)
  local cmd = vim.list_extend({ "svn", "--non-interactive" }, args)
  -- pawait: vim.system throws when it can't start svn (not installed).
  local ok, result = vim.async.pawait(3, vim.system, cmd, { cwd = cwd, text = true })
  -- The task resumes in vim.system's callback, a fast context where the buffer API fails (E5560).
  vim.async.await(1, vim.schedule)
  if not ok then
    return { code = -1, stdout = "" }
  end
  return { code = result.code, stdout = result.stdout or "" }
end

--- Runs `fn` as a task of the buffer's: detach closes it, and with it the svn it waits on. An error in it goes to
--- :messages; closing is not one.
---@param state utils.svn.Buf
---@param fn async fun()
---@return vim.async.Task
local function spawn(state, fn)
  -- Detached, so a task started from inside another (refresh from attach) is not closed with it.
  local task = vim.async.run(fn):detach()
  state.tasks[task] = true
  task:on_complete(function(err)
    state.tasks[task] = nil
    if err ~= nil and err ~= "closed" then
      vim.notify("SVN: " .. tostring(err), vim.log.levels.ERROR)
    end
  end)
  return task
end

--- Whether the buffer still has this state: false once it detached, was unloaded or attached again.
---@param buf integer
---@param state utils.svn.Buf
---@return boolean
local function live(buf, state)
  return bufs[buf] == state and vim.api.nvim_buf_is_valid(buf)
end

--- A path as svn reads it: a trailing @ is an empty peg revision, so an @ in the name stays part of the name.
---@param path string
---@return string
local function peg(path)
  return path .. "@"
end

local entities = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }

--- XML text with its five entities turned back into characters: a path may hold &.
---@param text string
---@return string
local function unescape(text)
  return (text:gsub("&(%a+);", entities))
end

--- The working copy root and repository-relative URL from `svn info --xml`, or nil when either is missing.
---@param xml string
---@return { root: string, url: string }?
function M.parse_info(xml)
  local root = xml:match("<wcroot%-abspath>(.-)</wcroot%-abspath>")
  local url = xml:match("<relative%-url>(.-)</relative%-url>")
  if not (root and url) then
    return nil
  end
  return { root = vim.fs.normalize(unescape(root)), url = vim.uri.decode(unescape(url)) }
end

--- What the statusline shows for a repository-relative URL. Work repos lay out `^/<Project>/trunk`,
--- `branches/<name>` and `tags/<name>`, in any case: trunk, the branch name alone as Git shows one, or tags/<name>.
--- Any other layout: the URL without ^/.
---@param url string
---@return string
function M.branch(url)
  local path = url:gsub("^%^/", "")
  local parts = vim.split(path, "/", { trimempty = true })
  for i, part in ipairs(parts) do
    local name = part:lower()
    if name == "trunk" then
      return "trunk"
    elseif name == "branches" and parts[i + 1] then
      return parts[i + 1]
    elseif name == "tags" and parts[i + 1] then
      return "tags/" .. parts[i + 1]
    end
  end
  return path
end

--- The buffer's file, or "" when it has none. A new file not yet on disk keeps its name, so it shows as added.
---@param buf integer
---@return string
local function buf_path(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return ""
  end
  return vim.fs.normalize(vim.uv.fs_realpath(name) or name)
end

--- Sets mini.diff's reference text; pcall, as the buffer may have been disabled while svn ran.
---@param buf integer
---@param text string?
local function set_ref(buf, text)
  pcall(require("mini.diff").set_ref_text, buf, text)
end

--- Sets the buffer's reference text: its BASE copy (`svn cat` reads a working-copy path at BASE, offline). A file
--- svn can't cat: '' when it is unversioned (?) or scheduled for addition (A), so every line shows as added, as
--- gitsigns' attach_to_untracked does; nothing for anything else (ignored, missing).
---@param buf integer
function M.refresh(buf)
  local state = bufs[buf]
  if not (state and state.root) then
    return
  end
  -- BASE may have moved: its blame goes with it.
  state.blame = nil
  local path = buf_path(buf)
  local dir = vim.fs.dirname(path)
  spawn(state, function()
    local cat = M.run({ "cat", "--", peg(path) }, dir)
    if not live(buf, state) then
      return
    end
    if cat.code == 0 then
      return set_ref(buf, cat.stdout)
    end
    local status = M.run({ "status", "--depth", "empty", "--", peg(path) }, dir)
    if not live(buf, state) then
      return
    end
    local flag = status.code == 0 and status.stdout:sub(1, 1) or ""
    set_ref(buf, (flag == "?" or flag == "A") and "" or nil)
  end)
end

--- Watches <root>/.svn for wc.db: svn update, commit and revert all write it, and BASE may have changed. SQLite
--- writes wc.db-journal beside it, so either name counts. Debounced: one update writes many times.
---@param root string
---@param buf integer
local function watch(root, buf)
  local w = watches[root]
  if not w then
    local event, timer = vim.uv.new_fs_event(), vim.uv.new_timer()
    if not (event and timer) then
      return
    end
    w = { event = event, timer = timer, bufs = {} }
    watches[root] = w
    event:start(root .. "/.svn", {}, function(err, filename)
      if err or not (filename == "wc.db" or filename == "wc.db-journal") then
        return
      end
      timer:stop()
      timer:start(200, 0, function()
        vim.schedule(function()
          for b in pairs(w.bufs) do
            M.refresh(b)
          end
        end)
      end)
    end)
  end
  w.bufs[buf] = true
end

--- Drops the buffer from its working copy's watcher, and stops the watcher when no buffer is left.
---@param root string
---@param buf integer
local function unwatch(root, buf)
  local w = watches[root]
  if not w then
    return
  end
  w.bufs[buf] = nil
  if next(w.bufs) == nil then
    w.event:stop()
    w.event:close()
    w.timer:stop()
    w.timer:close()
    watches[root] = nil
  end
end

-- Blame ----------------------------------------------------------------------------------------------------------

---@class utils.svn.BlameLine
---@field rev string
---@field author string
---@field date string ISO 8601, UTC, as svn writes it

--- The lines of `svn blame --xml`, by line number. Lines with no commit are left out.
---@param xml string
---@return table<integer, utils.svn.BlameLine>
function M.parse_blame(xml)
  local lines = {}
  for number, body in xml:gmatch('<entry%s+line%-number="(%d+)">(.-)</entry>') do
    local rev = body:match('revision="(%d+)"')
    if rev then
      lines[tonumber(number)] = {
        rev = rev,
        author = unescape(body:match("<author>(.-)</author>") or "?"),
        date = body:match("<date>(.-)</date>") or "",
      }
    end
  end
  return lines
end

--- The BASE line that a buffer line was, through mini.diff's hunks, or nil when the line is new or changed (not
--- committed yet). A delete hunk's buf_start is the line above the deleted lines.
---@param hunks { type: string, buf_start: integer, buf_count: integer, ref_start: integer, ref_count: integer }[]
---@param line integer
---@return integer?
function M.base_line(hunks, line)
  local offset = 0
  for _, hunk in ipairs(hunks) do
    local last = hunk.buf_start + hunk.buf_count - 1
    if hunk.buf_count > 0 and line >= hunk.buf_start and line <= last then
      return nil
    end
    local above = hunk.type == "delete" and hunk.buf_start < line or hunk.buf_count > 0 and last < line
    if above then
      offset = offset + hunk.ref_count - hunk.buf_count
    end
  end
  return line + offset
end

--- Seconds since the epoch of svn's UTC date (2026-12-01T14:21:48.123456Z), or nil when it doesn't parse.
---@param iso string
---@return integer?
local function epoch(iso)
  local y, mo, d, h, mi, s = iso:match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then
    return nil
  end
  -- os.time reads the table as local time; add the local offset from UTC back.
  local now = os.time()
  local offset = os.difftime(now, os.time(os.date("!*t", now) --[[@as osdateparam]]))
  local t = os.time { year = y, month = mo, day = d, hour = h, min = mi, sec = s, isdst = false }
  return math.floor(t + offset)
end

--- "3 days ago", as gitsigns' <author_time:%R> shows it.
---@param then_ integer seconds since the epoch
---@param now integer
---@return string
function M.relative_time(then_, now)
  local seconds = math.max(0, now - then_)
  if seconds < 60 then
    return "just now"
  end
  local units = {
    { 365 * 86400, "year" },
    { 30 * 86400, "month" },
    { 7 * 86400, "week" },
    { 86400, "day" },
    { 3600, "hour" },
    { 60, "minute" },
  }
  for _, unit in ipairs(units) do
    local count = math.floor(seconds / unit[1])
    if count >= 1 then
      return ("%d %s%s ago"):format(count, unit[2], count == 1 and "" or "s")
    end
  end
  return "just now"
end

local blame_ns = vim.api.nvim_create_namespace("barnt/svn_blame")

-- Log messages by "<root>@<rev>", as tasks: the message, or false when svn log failed.
---@type table<string, vim.async.Task>
local messages = {}

--- `cache[key]`, starting `fetch` as a task the first time. Every caller awaits that same task, so a key is asked once,
--- and later callers get the answer at once. Async.
---@async
---@param cache table
---@param key any
---@param fetch async fun(): any
---@return any
local function cached(cache, key, fetch)
  if cache[key] == nil then
    -- Detached: closing the caller's task (the cursor moved on) must not cancel an answer other callers wait for.
    cache[key] = vim.async.run(fetch):detach()
  end
  return vim.async.await(cache[key])
end

--- The buffer's BASE blame: `svn blame` at the BASE peg, so line numbers match the reference text. Contacts the
--- server; false when it fails (offline), until BASE changes. Async.
---@async
---@param buf integer
---@param state utils.svn.Buf
---@return table<integer, utils.svn.BlameLine>|false
local function get_blame(buf, state)
  return cached(state, "blame", function()
    local path = buf_path(buf)
    local result = M.run({ "blame", "--xml", "--", path .. "@BASE" }, vim.fs.dirname(path))
    return result.code == 0 and M.parse_blame(result.stdout) or false
  end)
end

--- The log message of a revision, from the file's history (it holds every revision its blame names). Async.
---@async
---@param buf integer
---@param state utils.svn.Buf
---@param rev string
---@return string|false
local function get_message(buf, state, rev)
  return cached(messages, state.root .. "@" .. rev, function()
    local path = buf_path(buf)
    local result = M.run({ "log", "--xml", "-r", rev, "--", path .. "@BASE" }, vim.fs.dirname(path))
    local message = result.code == 0 and result.stdout:match("<msg>(.-)</msg>") or nil
    return message and vim.trim(unescape(message)) or false
  end)
end

--- Where a buffer line came from: `{ uncommitted = true }` for a new or changed line, its BASE blame entry, or nil
--- when that is unknown (no BASE text yet, blame failed, the buffer detached). Async.
---@async
---@param buf integer
---@param state utils.svn.Buf
---@param line integer
---@return { uncommitted?: boolean, entry?: utils.svn.BlameLine }?
local function line_info(buf, state, line)
  local data = require("mini.diff").get_buf_data(buf)
  if not (data and data.ref_text) then
    return nil
  end
  local base = M.base_line(data.hunks, line)
  if not base then
    return { uncommitted = true }
  end
  local blame = get_blame(buf, state)
  local entry = live(buf, state) and blame and blame[base]
  return entry and { entry = entry } or nil
end

--- Whether current-line blame is on for the buffer: on unless <leader>ugb turned it off.
---@param buf integer
---@return boolean
local function blame_on(buf)
  return vim.b[buf].svn_blame ~= false
end

--- Whether `line` (1-based) has a diagnostic. tiny-inline-diagnostic draws its box at a window column over the line's
--- end, so a blame drawn after the box sat under it, half hidden: the diagnostic gets the line to itself.
---@param buf integer
---@param line integer
---@return boolean
local function has_diagnostic(buf, line)
  return #vim.diagnostic.get(buf, { lnum = line - 1 }) > 0
end

--- Current-line blame at the end of the cursor's line, formatted as gitsigns' current_line_blame_formatter in
--- lua/plugins/git/git.lua: `<author> | <relative time> - <summary>`. None on a line with a diagnostic.
---@param buf integer
function M.show_blame(buf)
  vim.api.nvim_buf_clear_namespace(buf, blame_ns, 0, -1)
  local state = bufs[buf]
  -- The previous line's blame, if svn is still answering for it: its line is no longer the cursor's.
  if state and state.blame_task then
    state.blame_task:close()
  end
  if not (state and state.root) or not blame_on(buf) or vim.api.nvim_get_current_buf() ~= buf then
    return
  end
  local line = vim.fn.line(".")
  if has_diagnostic(buf, line) then
    return
  end
  --- Draws `text` at the end of the line, unless the cursor moved, the buffer went or a diagnostic came while svn
  --- ran.
  local function draw(text)
    if
      vim.api.nvim_get_current_buf() ~= buf
      or vim.fn.line(".") ~= line
      or not blame_on(buf)
      or has_diagnostic(buf, line)
    then
      return
    end
    vim.api.nvim_buf_clear_namespace(buf, blame_ns, 0, -1)
    vim.api.nvim_buf_set_extmark(buf, blame_ns, line - 1, 0, {
      virt_text = { { "  " .. text, "SvnBlame" } },
      virt_text_pos = "eol",
      hl_mode = "combine",
      -- gitsigns' virt_text_priority. Higher eol text is drawn first, so diagnostics (tiny-inline-diagnostic, 2048)
      -- come before the blame; the default (4096) put the blame first.
      priority = 100,
    })
  end
  state.blame_task = spawn(state, function()
    local info = line_info(buf, state, line)
    if not info then
      return
    end
    if info.uncommitted then
      return draw("Not committed yet")
    end
    local when = epoch(info.entry.date)
    local text = info.entry.author .. " | " .. (when and M.relative_time(when, os.time()) or info.entry.date)
    -- Shown now, and again with the log summary once svn log answers.
    draw(text)
    local message = get_message(buf, state, info.entry.rev)
    if message then
      draw(text .. " - " .. vim.split(message, "\n", { plain = true })[1])
    end
  end)
end

--- `<leader>hb`: the cursor line's revision, author, date and whole log message in a float.
---@param buf integer
function M.blame_line(buf)
  local state = bufs[buf]
  if not (state and state.root) then
    return
  end
  local line = vim.fn.line(".")
  spawn(state, function()
    local info = line_info(buf, state, line)
    if not info then
      return
    end
    local lines
    if info.uncommitted then
      lines = { "Not committed yet" }
    else
      local message = get_message(buf, state, info.entry.rev)
      local when = epoch(info.entry.date)
      lines = {
        ("r%s  %s  %s"):format(info.entry.rev, info.entry.author, when and os.date("%Y-%m-%d %H:%M", when) or ""),
        "",
      }
      vim.list_extend(lines, message and vim.split(message, "\n", { plain = true }) or { "(no message)" })
    end
    vim.lsp.util.open_floating_preview(lines, "", { border = "rounded", focus_id = "svn_blame" })
  end)
end

--- `<leader>ugb`: current-line blame off or on again for the buffer.
---@param buf integer
function M.toggle_blame(buf)
  vim.b[buf].svn_blame = not blame_on(buf)
  M.show_blame(buf)
end

--- The SVN keys for one buffer, on the same keys as Utils.git.gitsigns_on_attach. No stage keys: SVN has no index.
---@param buf integer
function M.on_attach(buf)
  local diff = require("mini.diff")
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
  end
  local function nav(direction)
    diff.goto_hunk(direction)
  end
  local function reset(line_start, line_end)
    diff.do_hunks(buf, "reset", { line_start = line_start, line_end = line_end })
  end

  -- Navigation
  map("n", "]h", Utils.git.hunk_motion("next", nav), "Next Hunk")
  map("n", "[h", Utils.git.hunk_motion("prev", nav), "Previous Hunk")

  -- Actions
  map("n", "<leader>hr", function()
    reset(vim.fn.line("."), vim.fn.line("."))
  end, "Reset Hunk")
  map("v", "<leader>hr", function()
    local a, b = vim.fn.line("."), vim.fn.line("v")
    vim.cmd.normal { "\27", bang = true }
    reset(math.min(a, b), math.max(a, b))
  end, "Reset Hunk (Visual)")
  map("n", "<leader>hR", function()
    diff.do_hunks(buf, "reset")
  end, "Reset Buffer")
  map("n", "<leader>hp", function()
    diff.toggle_overlay(buf)
  end, "Preview Hunks (Overlay)")
  map("n", "<leader>hd", M.diff_this, "Diff This (BASE)")

  -- Quickfix
  map("n", "<leader>hq", function()
    vim.fn.setqflist(diff.export("qf", { scope = "current" }))
    vim.cmd.copen()
  end, "Buffer Hunks to Quickfix")
  map("n", "<leader>hQ", function()
    vim.fn.setqflist(diff.export("qf", { scope = "all" }))
    vim.cmd.copen()
  end, "All Hunks to Quickfix")

  -- Blame
  map("n", "<leader>hb", function()
    M.blame_line(buf)
  end, "Blame Line")
  map("n", "<leader>ugb", function()
    M.toggle_blame(buf)
  end, "Toggle: Current Line Blame (SVN)")

  -- Text object
  map({ "o", "x" }, "ih", diff.textobject, "Inner Hunk")

  -- Current-line blame, on by default as gitsigns' current_line_blame: shown when the cursor rests, gone when it
  -- moves or the buffer is left.
  local group = vim.api.nvim_create_augroup("barnt/svn_blame." .. buf, { clear = true })
  vim.api.nvim_create_autocmd("CursorHold", {
    group = group,
    buf = buf,
    desc = "SVN current-line blame",
    callback = function()
      M.show_blame(buf)
    end,
  })
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter", "BufLeave" }, {
    group = group,
    buf = buf,
    desc = "Clear the SVN current-line blame",
    callback = function()
      vim.api.nvim_buf_clear_namespace(buf, blame_ns, 0, -1)
    end,
  })
  -- Diagnostics often arrive after the cursor rested (the server answers later): a new one on the line removes the
  -- blame, a fixed one brings it back, without waiting for the next CursorHold.
  vim.api.nvim_create_autocmd("DiagnosticChanged", {
    group = group,
    buf = buf,
    desc = "SVN current-line blame after a diagnostic change",
    callback = function()
      if vim.api.nvim_get_current_buf() == buf and vim.fn.mode() == "n" then
        M.show_blame(buf)
      end
    end,
  })
end

--- `<leader>hd`: the current buffer beside its BASE text in diff mode, BASE on the left as gitsigns' diffthis puts
--- the index. The BASE buffer is a scratch buffer that goes when its window closes.
function M.diff_this()
  local buf = vim.api.nvim_get_current_buf()
  local data = require("mini.diff").get_buf_data(buf)
  if not (data and data.ref_text) then
    return vim.notify("No SVN BASE text for this buffer", vim.log.levels.WARN)
  end
  local lines = vim.split(data.ref_text, "\n", { plain = true })
  if lines[#lines] == "" then
    table.remove(lines)
  end
  local filetype = vim.bo[buf].filetype
  vim.cmd.diffthis()
  vim.cmd("leftabove vnew")
  local base = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(base, 0, -1, false, lines)
  vim.bo[base].buftype = "nofile"
  vim.bo[base].bufhidden = "wipe"
  vim.bo[base].modifiable = false
  vim.bo[base].filetype = filetype
  -- A second split of the same file would clash on the name; the first keeps it.
  pcall(vim.api.nvim_buf_set_name, base, "svn://BASE/" .. vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t"))
  vim.cmd.diffthis()
  vim.cmd.wincmd("p")
end

--- The source's attach: `svn info` on the file's folder, then the watcher and the reference text, or
--- MiniDiff.fail_attach when the folder is not in a working copy. false when there is nothing to ask about.
---@param buf integer
---@return false?
local function attach(buf)
  if bufs[buf] ~= nil then
    return false
  end
  local path = buf_path(buf)
  if path == "" then
    return false
  end
  local state = { tasks = {} } ---@type utils.svn.Buf
  bufs[buf] = state
  -- The folder, not the file: it is versioned even when the file is not.
  local dir = vim.fs.dirname(path)
  spawn(state, function()
    local result = M.run({ "info", "--xml", "--", peg(dir) }, dir)
    if not live(buf, state) then
      return
    end
    local info = result.code == 0 and M.parse_info(result.stdout) or nil
    if not info then
      state.failed = true
      return require("mini.diff").fail_attach(buf)
    end
    state.root = info.root
    vim.b[buf].svn_root = info.root
    vim.b[buf].svn_branch = M.branch(info.url)
    watch(info.root, buf)
    M.on_attach(buf)
    M.refresh(buf)
  end)
end

--- The source's detach, called when mini.diff disables the buffer (:edit, unload).
---@param buf integer
local function detach(buf)
  local state = bufs[buf]
  bufs[buf] = nil
  if state then
    -- Stops the svn calls still running for it. The shared blame and log tasks are detached and finish anyway.
    for task in pairs(state.tasks) do
      task:close()
    end
  end
  if state and state.root then
    unwatch(state.root, buf)
  end
  if vim.api.nvim_buf_is_valid(buf) then
    vim.b[buf].svn_root, vim.b[buf].svn_branch = nil, nil
  end
end

--- The mini.diff source. No apply_hunks: SVN has nothing to stage.
---@return table
function M.source()
  local group = vim.api.nvim_create_augroup("barnt/svn", { clear = true })
  -- gitsigns' current-line blame colour (GitSignsCurrentLineBlame links to NonText). A colorscheme clears it.
  local function set_hl()
    vim.api.nvim_set_hl(0, "SvnBlame", { link = "NonText", default = true })
  end
  set_hl()
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, desc = "SVN blame colour", callback = set_hl })
  -- mini.diff disables on unload, but a buffer that never attached has no source to detach; forget it so :edit
  -- asks again.
  vim.api.nvim_create_autocmd("BufUnload", {
    group = group,
    desc = "Forget the buffer's SVN state",
    callback = function(ev)
      bufs[ev.buf] = nil
    end,
  })
  -- A new file has no status until it is written; ask again then.
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    desc = "SVN status of a newly written file",
    callback = function(ev)
      local data = bufs[ev.buf] and bufs[ev.buf].root and require("mini.diff").get_buf_data(ev.buf)
      if data and data.ref_text == nil then
        M.refresh(ev.buf)
      end
    end,
  })
  return { name = "svn", attach = attach, detach = detach }
end

return M
