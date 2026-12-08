-- The solution view: Snacks' explorer in a second mode, showing a Visual Studio solution as Solution Explorer does.
-- This part is the finder's data: which nodes are open, the rows the picker shows, and opening the way to a file. The
-- mode switch inside the explorer comes on top of it.
-- Spec: https://claude.ai/artifact/KskXq75AZbnvY6CSo1yyoo
--
-- Rows are tables shaped as Snacks' tree formatter and explorer read them (snacks.picker.format.tree and the
-- explorer's own items): `parent` and `last` draw the tree, `open` and `dir` the folder icons, `file` the file icon and
-- what opening a row opens. Those field names are Snacks internals; the guard in the mode switch catches a change.

local solution = require("utils.solution")

---@class utils.solution_view
local M = {}

-- Icons for the rows that have no file icon of their own. Folders and filters use the explorer's folder icons, files
-- their file type's.
M.icons = {
  -- nf-cod-project, U+EB30, as UTF-8 bytes: an editor or tool can drop a private-use character typed in directly
  -- (it happened here once), escapes survive. LuaJIT has no \u{} escape.
  project = "\238\172\176 ",
}

-- After a project's name, dimmed; "" for none.
M.project_suffix = " (Project)"

local project_hl_ready = false

--- Defines SolutionViewProject, the project names' group: the explorer's folder colour, in bold. Copied from
--- SnacksPickerDirectory (a link can't add bold) when the first row is drawn, not when this module loads: it loads
--- while Snacks' options are built, before Snacks defines its groups. Made again after a colour scheme change.
local function ensure_project_hl()
  if project_hl_ready then
    return
  end
  local base = vim.api.nvim_get_hl(0, { name = "SnacksPickerDirectory", link = false })
  base.bold = true
  base.default = nil
  vim.api.nvim_set_hl(0, "SolutionViewProject", base)
  project_hl_ready = true
end
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("user_solution_view_hl", { clear = true }),
  callback = function()
    project_hl_ready = false
  end,
})

---@class utils.solution_view.State
---@field path string the solution (or project) file
---@field root utils.solution.Node
---@field stamp string the solution file's mtime when `root` was read
---@field open table<string, boolean> node ids; the solution is open unless closed
---@field spelling table<string, string> a revealed path's own spelling, by its lower case: the row's `file` uses it,
---so Snacks' reveal (an exact `item.file == path`) finds the row when the project spells the path differently
---@field followed? string the main window's file last revealed
---@field git_root? string|false the solution's repository; false when it is in none
---@field loaded table<string, boolean> project ids whose items have been read
---@field loading? { done: fun()[], slice: fun()[] } M.load_all is reading the rest; called at the end, after each slice

---@class utils.solution_view.Row: snacks.picker.finder.Item
---@field id string the node's
---@field node utils.solution.Node
---@field kind utils.solution.Kind
---@field text string what search matches: the node's name
---@field file? string the node's path: files, projects and the solution
---@field dir boolean a row that holds others (or could, as an empty filter)
---@field open boolean
---@field parent? utils.solution_view.Row
---@field last boolean the last of its siblings
---@field missing? boolean a file the project lists that isn't on disk
---@field warning? string a file whose path couldn't be worked out
---@field sort string the row's place, for the picker's sort when nothing is typed

--- The solution file's modification time as a string, "-" when it is gone: M.state reads the solution again when it
--- differs. Nanoseconds too, so a save within the same second still counts (utils/solution.lua has the same stamp).
---@param path string
---@return string
local function stamp(path)
  local stat = vim.uv.fs_stat(path)
  return stat and (stat.mtime.sec .. "." .. stat.mtime.nsec) or "-"
end

---@type table<string, utils.solution_view.State>
local states = {}

--- The view's state for a solution, kept for the session so the open nodes survive closing the explorer and switching
--- modes. Read again when the solution file has changed; open ids carry over, as they are stable.
---@param path string
---@return utils.solution_view.State? state, string? err
function M.state(path)
  path = vim.fs.normalize(path)
  local key = path:lower()
  local state = states[key]
  local now = stamp(path)
  if state and state.stamp == now then
    return state
  end
  local root, err = solution.read(path)
  if not root then
    return nil, err
  end
  state = {
    path = path,
    root = root,
    stamp = now,
    open = state and state.open or {},
    spelling = state and state.spelling or {},
    followed = state and state.followed,
    -- Not carried over: the solution read again has new project nodes, none of them read yet.
    loaded = {},
  }
  states[key] = state
  return state
end

--- Forgets every state, as a new session would.
function M.reset()
  states = {}
end

-- Solution Explorer's order: what holds others first (solution folders, filters, folders), then projects, then files;
-- each by name, ignoring case.
local RANK = { folder = 0, filter = 0, dir = 0, project = 1, file = 2 }

--- Children in Solution Explorer's order (RANK, then name). A copy: the nodes are the data layer's, cached and shared,
--- and sorting them in place would reorder what solution.lua returns to every other caller. The id breaks ties, so
--- two items of one name keep one order between refreshes and the cursor doesn't jump.
---@param nodes utils.solution.Node[]
---@return utils.solution.Node[]
local function sorted(nodes)
  local copy = vim.list_slice(nodes)
  table.sort(copy, function(a, b)
    local ra, rb = RANK[a.kind] or 3, RANK[b.kind] or 3
    if ra ~= rb then
      return ra < rb
    end
    local na, nb = a.name:lower(), b.name:lower()
    if na ~= nb then
      return na < nb
    end
    return a.id < b.id
  end)
  return copy
end

--- Whether a node shows its children. The solution starts open and everything else closed, as Solution Explorer opens
--- a solution, so `state.open` only stores the exceptions: an open project or filter, a closed solution.
---@param state utils.solution_view.State
---@param node utils.solution.Node
---@return boolean
function M.is_open(state, node)
  if node.kind == "solution" then
    return state.open[node.id] ~= false
  end
  return state.open[node.id] == true
end

--- A node's children, loading a project's items when it opens.
---@param node utils.solution.Node
---@return utils.solution.Node[]
local function children(node)
  if node.kind == "project" then
    node.children = solution.items(node)
  end
  return node.children
end

---@class utils.solution_view.Marks
---@field status fun(path: string): string? git's two-letter status for a lower-case path ("!!" = ignored)
---@field severity table<string, integer> the worst diagnostic severity by lower-case path

--- The rows the picker shows: every node whose parents are all open, depth first, in Solution Explorer's order. With
--- `marks`, file rows carry git's status and the worst diagnostic, in the fields Snacks' file formatter draws
--- (`status`, `ignored`, `severity`), as the file view's rows do.
---
--- With `all` (a search), every node as if open, for the matcher to narrow; a project not read yet adds no children
--- (M.load_all reads them in the background, so a search never waits for a whole solution).
---@param state utils.solution_view.State
---@param marks? utils.solution_view.Marks
---@param all? boolean
---@return utils.solution_view.Row[]
function M.items(state, marks, all)
  local rows = {} ---@type utils.solution_view.Row[]

  ---@param node utils.solution.Node
  ---@return utils.solution.Node[]
  local function kids_of(node)
    if node.kind ~= "project" then
      return node.children
    elseif all and not state.loaded[node.id] then
      return {}
    end
    state.loaded[node.id] = true
    return children(node)
  end

  ---@param node utils.solution.Node
  ---@param parent? utils.solution_view.Row
  ---@param last boolean
  local function add(node, parent, last)
    local open = node.kind ~= "file" and (all or M.is_open(state, node))
    local row = {
      id = node.id,
      node = node,
      kind = node.kind,
      text = node.name,
      file = node.path and (state.spelling[node.path:lower()] or node.path),
      dir = node.kind ~= "file",
      open = open,
      parent = parent,
      last = last,
      warning = node.warning,
      -- Not in a search: a disk check per file is 57 µs on Windows, 130 of the 157 ms a search of the wxWidgets
      -- samples' 2270 files took to start. The tree checks only the files it shows.
      missing = not all and node.kind == "file" and node.path ~= nil and vim.uv.fs_stat(node.path) == nil or nil,
      sort = ("%06d"):format(#rows + 1),
    }
    if marks and node.kind == "file" and node.path then
      local key = node.path:lower()
      row.status = marks.status(key)
      row.ignored = row.status == "!!" or nil
      row.severity = marks.severity[key]
    end
    table.insert(rows, row)
    if open then
      local kids = sorted(kids_of(node))
      for i, child in ipairs(kids) do
        add(child, row, i == #kids)
      end
    end
  end

  add(state.root, nil, true)
  return rows
end

-- Milliseconds of project reading per slice in M.load_all, between which the editor runs.
M.load_slice_ms = 10

--- Reads every project's items in the background, a slice at a time, calling `on_slice` after each slice and `on_done`
--- once all are read. The wxWidgets samples (130 projects) take 1.7 s in one go, which a search would freeze for.
--- Projects read for the tree already count as read. Called while a load runs (the explorer's search and the files
--- picker both start one), the callbacks join that load. Nothing left to read: neither is called.
---@param state utils.solution_view.State
---@param on_done? fun()
---@param on_slice? fun()
function M.load_all(state, on_done, on_slice)
  local load = state.loading
  if load then
    load.done[#load.done + 1] = on_done
    load.slice[#load.slice + 1] = on_slice
    return
  end
  local queue = {} ---@type utils.solution.Node[]
  for node in solution.walk(state.root) do
    if node.kind == "project" and not state.loaded[node.id] then
      table.insert(queue, node)
    end
  end
  if #queue == 0 then
    return
  end
  load = { done = { on_done }, slice = { on_slice } }
  state.loading = load
  local function step()
    -- At least one project a slice, whatever the time: a while loop that checked the time first would never move on
    -- with a slice of 0 ms.
    local start = vim.uv.hrtime()
    repeat
      local project = table.remove(queue, 1)
      children(project)
      state.loaded[project.id] = true
    until #queue == 0 or (vim.uv.hrtime() - start) / 1e6 >= M.load_slice_ms
    -- A timer, not vim.schedule: callbacks scheduled while Neovim runs its queue run in that same pass, so the whole
    -- load ran without a break for keys (measured: 218 ms in one stretch). A timer gives the event loop a turn.
    if #queue > 0 then
      for _, fn in ipairs(load.slice) do
        fn()
      end
      return vim.defer_fn(step, 1)
    end
    state.loading = nil
    for _, fn in ipairs(load.done) do
      fn()
    end
  end
  vim.defer_fn(step, 1)
end

--- Opens or closes a node, storing only what differs from the default (see M.is_open): closing the solution is
--- stored as false, closing anything else removes its entry. Written as branches, not `a and false or nil`: that
--- idiom gives nil when its middle is false, and the closed solution was never stored.
---@param state utils.solution_view.State
---@param id string
---@param open boolean
function M.set_open(state, id, open)
  if open then
    state.open[id] = true
  elseif id == state.root.id then
    state.open[id] = false
  else
    state.open[id] = nil
  end
end

--- Opens a closed node or closes an open one: <CR> and l on a row that holds others. A node not loaded (inside a
--- project not read yet) is left alone; the view only toggles rows it shows, which are loaded.
---@param state utils.solution_view.State
---@param id string
function M.toggle(state, id)
  local node = M.find(state, id)
  if node then
    M.set_open(state, id, not M.is_open(state, node))
  end
end

--- Closes everything below the solution, which stays open.
---@param state utils.solution_view.State
function M.close_all(state)
  state.open = {}
end

--- A loaded node by id: the solution's tree and the items of projects read so far.
---@param state utils.solution_view.State
---@param id string
---@return utils.solution.Node?
function M.find(state, id)
  for node in solution.walk(state.root) do
    if node.id == id then
      return node
    end
  end
end

--- Opens the way to a file: its solution folders, its project and its filters, so the row shows. The solution's own
--- nodes (a project file, a solution item) first; then the projects that may hold it (solution.may_contain), in the
--- tree's order. Returns the file's node id, or nil when no project lists it (the open nodes are left as they were).
---@param state utils.solution_view.State
---@param path string
---@return string?
function M.reveal(state, path)
  local key = vim.fs.normalize(path):lower()

  ---@param chain utils.solution.Node[]
  local function open_chain(chain)
    for _, node in ipairs(chain) do
      M.set_open(state, node.id, true)
    end
  end

  -- Depth first over the solution's own nodes, with the chain of parents for each; projects' items searched after.
  local projects = {} ---@type { node: utils.solution.Node, chain: utils.solution.Node[] }[]
  local found ---@type string?
  local function visit(node, chain)
    if found then
      return
    end
    if node.path and node.path:lower() == key and node.kind ~= "solution" then
      open_chain(chain)
      state.spelling[key] = vim.fs.normalize(path)
      found = node.id
      return
    end
    if node.kind == "project" then
      table.insert(projects, { node = node, chain = chain })
      return
    end
    local next_chain = vim.list_extend(vim.list_slice(chain), { node })
    for _, child in ipairs(node.children) do
      visit(child, next_chain)
    end
  end
  visit(state.root, {})
  if found then
    return found
  end

  for _, p in ipairs(projects) do
    if solution.may_contain(p.node, path) then
      local function search(node, chain)
        for _, child in ipairs(children(node)) do
          if child.kind == "file" and child.path and child.path:lower() == key then
            return child, chain
          end
          if child.kind ~= "file" then
            local hit, hit_chain = search(child, vim.list_extend(vim.list_slice(chain), { child }))
            if hit then
              return hit, hit_chain
            end
          end
        end
      end
      local hit, chain = search(p.node, vim.list_extend(vim.list_slice(p.chain), { p.node }))
      if hit then
        open_chain(chain)
        state.spelling[key] = vim.fs.normalize(path)
        return hit.id
      end
    end
  end
end

-- Marks: git status and diagnostics -----------------------------------------------------------------------------------
--
-- The file view takes both from Snacks' filesystem tree (snacks.explorer.git and .diagnostics write them onto
-- Tree:find(path) nodes under the explorer's cwd). A solution's files can lie outside the cwd ($(SolutionDir)...,
-- ..\shared), so the solution view keeps its own: `git status` per repository, read as Snacks reads it, and
-- vim.diagnostic.get() per file.

-- Seconds before a repository's status is read again without a reason (a save, focus coming back, u).
M.git_ttl = 30

---@class utils.solution_view.Git
---@field files table<string, string> status by lower-case path
---@field dirs { prefix: string, status: string }[] a folder's status for everything under it (untracked, ignored)
---@field last integer os.time() of the last read
---@field running? boolean
---@field dirty? boolean read again on the next refresh, whatever its age

---@type table<string, utils.solution_view.Git>
local repos = {}

--- Parses `git status --porcelain=v1 -z` output. A rename or copy is followed by its old path, a chunk with no status
--- of its own, which is skipped: read as an entry, a path like "ab cd.txt" would pass for status "ab".
---@param root string the repository, normalized
---@param out string
---@return table<string, string> files, { prefix: string, status: string }[] dirs
function M.parse_git_status(root, out)
  local files, dirs = {}, {}
  local chunks = vim.split(out, "\0", { plain = true })
  local i = 1
  while i <= #chunks do
    local status, file = chunks[i]:match("^(..) (.+)$")
    if status then
      local path = (root .. "/" .. file):lower()
      if path:sub(-1) == "/" then
        table.insert(dirs, { prefix = path, status = status })
      else
        files[path] = status
      end
      if status:find("[RC]") then
        i = i + 1
      end
    end
    i = i + 1
  end
  return files, dirs
end

--- Reads a repository's status in the background when it is older than M.git_ttl or marked dirty; `on_change` runs
--- when the result differs from the last one.
---@param root string
---@param on_change? fun()
function M.git_update(root, on_change)
  local key = root:lower()
  local repo = repos[key] or { files = {}, dirs = {}, last = 0 }
  repos[key] = repo
  if repo.running or (not repo.dirty and os.time() - repo.last < M.git_ttl) then
    return
  end
  repo.running, repo.dirty = true, false
  -- The arguments Snacks' explorer uses (snacks.explorer.git), so both views mark the same files.
  local cmd = {
    "git",
    "--no-pager",
    "--no-optional-locks",
    "status",
    "--porcelain=v1",
    "--ignored=matching",
    "-z",
    "-unormal",
  }
  local ok = pcall(vim.system, cmd, { cwd = root, text = true }, function(result)
    vim.schedule(function()
      repo.running, repo.last = false, os.time()
      if result.code ~= 0 then
        return
      end
      local files, dirs = M.parse_git_status(root, result.stdout or "")
      local changed = not vim.deep_equal(files, repo.files) or not vim.deep_equal(dirs, repo.dirs)
      repo.files, repo.dirs = files, dirs
      if changed and on_change then
        on_change()
      end
    end)
  end)
  if not ok then
    repo.running = false
  end
end

--- Marks every repository holding `path` (or all, without one) to be read again on the next refresh.
---@param path? string
function M.git_dirty(path)
  local key = path and vim.fs.normalize(path):lower()
  for root, repo in pairs(repos) do
    if not key or key == root or key:sub(1, #root + 1) == root .. "/" then
      repo.dirty = true
    end
  end
end

--- Git's status for a lower-case path, from the repositories read so far: its own, else its folder's.
---@param key string
---@return string?
function M.git_status_of(key)
  for _, repo in pairs(repos) do
    local status = repo.files[key]
    if status then
      return status
    end
    for _, dir in ipairs(repo.dirs) do
      if key:sub(1, #dir.prefix) == dir.prefix then
        return dir.status
      end
    end
  end
end

--- The worst diagnostic severity of each file with diagnostics, by lower-case path.
---@return table<string, integer>
function M.severities()
  local out = {}
  for _, d in ipairs(vim.diagnostic.get()) do
    local name = d.bufnr and vim.api.nvim_buf_is_valid(d.bufnr) and vim.api.nvim_buf_get_name(d.bufnr) or ""
    if name ~= "" then
      local key = vim.fs.normalize(name):lower()
      local severity = tonumber(d.severity) or vim.diagnostic.severity.INFO
      out[key] = math.min(out[key] or severity, severity)
    end
  end
  return out
end

--- The marks for one refresh: git's status looked up per file from what the repositories' last reads found, and the
--- diagnostics gathered once (vim.diagnostic.get() walks every buffer, too slow to call per row).
---@return utils.solution_view.Marks
local function marks()
  return { status = M.git_status_of, severity = M.severities() }
end

-- The mode switch ---------------------------------------------------------------------------------------------------
--
-- Snacks internals used below, each behind M.guard in solution mode (file mode calls Snacks unchanged, unguarded):
--   snacks.picker.source.explorer: explorer(opts, ctx), the file-mode finder; get_state(picker), which starts the
--     explorer's follow_file autocmds when the picker opens in solution mode; setup(opts), the explorer's config hook,
--     which sets actions.confirm (so ours is set after it).
--   snacks.explorer.actions: actions.* (file-mode actions), update(picker, { target }) and reveal(picker, path).
--   snacks.picker.format: file(item, picker) and tree(item, picker), for the rows.
--   picker: cwd(), current(), iter(), find({ on_done }), main (the main window), input:set(), list:view(idx),
--     list:set_target(), matcher.opts.keep_parents.
-- A Snacks update that changes one of these makes the guard warn once and keep the explorer in file mode; the test
-- "Snacks internals the solution view uses" in tests/test_solution_view.lua names the one that moved.

-- Kept across sessions: the mode each solution was last shown in (`modes`, by the solution's path), and the solution
-- chosen for a folder that holds several (`solutions`, by the folder's path). Lower-case keys.
M.store_file = vim.fs.joinpath(vim.fn.stdpath("state"), "solution-view.json")

--- The state file, always with both tables: a missing file, a file from an older version without `solutions`, or one
--- that doesn't parse all read as empty, so a damaged file costs the remembered choices, never the explorer.
---@return { modes: table<string, "file"|"solution">, solutions: table<string, string> }
local function read_store()
  local data
  local f = io.open(M.store_file, "rb")
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    data = ok and type(decoded) == "table" and decoded or nil
  end
  data = data or {}
  data.modes = type(data.modes) == "table" and data.modes or {}
  data.solutions = type(data.solutions) == "table" and data.solutions or {}
  return data
end

--- Writes the whole state file. Read, change and write happen in one call each time (remember_mode,
--- remember_solution), so two Neovims don't lose each other's choices beyond the one being written.
---@param data { modes: table, solutions: table }
local function write_store(data)
  vim.fn.mkdir(vim.fs.dirname(M.store_file), "p")
  local f = io.open(M.store_file, "wb")
  if f then
    -- vim.json.encode writes an empty table as [], which reads back as a list; vim.empty_dict keeps it an object.
    f:write(vim.json.encode {
      modes = next(data.modes) and data.modes or vim.empty_dict(),
      solutions = next(data.solutions) and data.solutions or vim.empty_dict(),
    })
    f:close()
  end
end

--- The view a solution was last shown in, nil the first time. By the solution's path in lower case: the same
--- solution opened through another spelling of its path is still the same solution.
---@param solution_path string
---@return "file"|"solution"|nil
function M.remembered_mode(solution_path)
  return read_store().modes[solution_path:lower()]
end

--- Remembers the view for a solution, so <leader>e opens it there next time. Called on every switch (S, gs), not on
--- exit: a crash or a closed terminal keeps the last choice.
---@param solution_path string
---@param mode "file"|"solution"
function M.remember_mode(solution_path, mode)
  local data = read_store()
  data.modes[solution_path:lower()] = mode
  write_store(data)
end

--- The solution chosen for the folder that holds `candidates`, if it is still one of them.
---@param candidates string[] normalized paths, all in one folder
---@return string?
function M.remembered_solution(candidates)
  local chosen = candidates[1] and read_store().solutions[vim.fs.dirname(candidates[1]):lower()]
  for _, path in ipairs(candidates) do
    if path:lower() == chosen then
      return path
    end
  end
end

--- Remembers which solution a folder with several shows, by the folder (Brent: ask the first time, then keep the
--- choice until gs). Keyed by the folder, not the cwd: starting Neovim in a subfolder below it finds the same choice.
---@param solution_path string
function M.remember_solution(solution_path)
  local data = read_store()
  data.solutions[vim.fs.dirname(solution_path):lower()] = solution_path:lower()
  write_store(data)
end

---@class utils.solution_view.PickerState
---@field cwd string
---@field candidates string[] the solutions in the nearest folder at or above cwd that has any
---@field solution? string the one shown in solution mode; nil while several wait for a choice
---@field mode "file"|"solution"
---@field asked? boolean the choice was offered once for this cwd (cancelling it is not asked again until S or gs)

---@type table<snacks.Picker, utils.solution_view.PickerState>
local pickers = setmetatable({}, { __mode = "k" })

--- The solutions for a folder and the one it shows: the candidates are the solutions in the nearest folder at or above
--- `cwd` that has any; the solution is the only candidate, or the one chosen for their folder before, else nil. The
--- explorer and the files picker (lua/utils/solution_files.lua) both ask here, so they never disagree.
---@param cwd string
---@return string[] candidates, string? solution
function M.solution_for_cwd(cwd)
  local candidates = vim.tbl_map(vim.fs.normalize, require("utils.vcxproj").find(cwd))
  return candidates, #candidates == 1 and candidates[1] or M.remembered_solution(candidates)
end

--- The picker's mode and solution, worked out again when its cwd changes. One solution, or one chosen for its folder
--- before: shown in the mode last used for it, else in solution mode, as Visual Studio opens a solution. Several and
--- none chosen yet: the file view until M.choose_solution has asked, which the finder does by itself the first time;
--- the choice then holds, across sessions, until gs.
---@param picker snacks.Picker
---@return utils.solution_view.PickerState
function M.picker_state(picker)
  local cwd = picker:cwd()
  local ps = pickers[picker]
  if ps and ps.cwd == cwd then
    return ps
  end
  local candidates, solution = M.solution_for_cwd(cwd)
  ps = { cwd = cwd, candidates = candidates, solution = solution, mode = "file" }
  if solution then
    ps.mode = M.remembered_mode(solution) or "solution"
  end
  pickers[picker] = ps
  return ps
end

-- Set once a guarded call failed: the solution view stays off for the session, the explorer works as Snacks made it.
M.broken = false

--- Runs `fn`; an error turns the solution view off for the session with one warning that names the step and where to
--- look, instead of breaking the explorer.
---@param name string
---@param fn fun(...): ...
---@return ...
function M.guard(name, fn, ...)
  local result = { pcall(fn, ...) }
  if result[1] then
    return unpack(result, 2)
  end
  if not M.broken then
    M.broken = true
    vim.notify(
      ("Solution view: %s failed: %s\nA Snacks update may have changed what it uses: compare snacks.nvim's CHANGELOG and "):format(
        name,
        tostring(result[2])
      )
        .. "lua/snacks/explorer/ with the notes in lua/utils/solution_view.lua. The explorer stays in file mode.",
      vim.log.levels.WARN
    )
  end
end

--- Whether the picker shows the solution view. False for good once the guard tripped (M.broken), so every wrapper
--- then falls through to Snacks' own code and the explorer works as Snacks made it.
---@param picker snacks.Picker
---@return boolean
local function solution_mode(picker)
  return not M.broken and M.picker_state(picker).mode == "solution"
end

--- The file in the picker's main window, if it is a file on disk.
---@param picker snacks.Picker
---@return string?
local function main_file(picker)
  local win = picker.main
  if not (win and vim.api.nvim_win_is_valid(win)) then
    return nil
  end
  local buf = vim.api.nvim_win_get_buf(win)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype ~= "" or name == "" or not vim.uv.fs_stat(name) then
    return nil
  end
  return vim.fs.normalize(name)
end

--- Puts the cursor on the row with this node id.
---@param picker snacks.Picker
---@param id string
local function cursor_to(picker, id)
  for item, idx in picker:iter() do
    if item.id == id then
      picker.list:view(idx)
      return
    end
  end
end

--- The state of the solution the picker shows. Asserts, rather than returning nil: it is only called in solution
--- mode, which needs a solution, so a nil here is a bug, and the guard around every caller turns it into the one
--- warning instead of a half-drawn view.
---@param picker snacks.Picker
---@return utils.solution_view.State
local function picker_solution(picker)
  return assert(M.state(assert(M.picker_state(picker).solution)))
end

--- The explorer's finder: Snacks' own in file mode; in solution mode the rows of M.items, after opening the way to the
--- main window's file when it changed since the last time (so closing a node with h doesn't reopen it).
---@param opts snacks.picker.Config
---@param ctx snacks.picker.finder.ctx
function M.finder(opts, ctx)
  local picker = ctx.picker
  -- Several solutions here and none chosen: the file view now, and the question once the explorer has settled. Asked
  -- at once (vim.schedule), Snacks' select opened while the explorer was still opening; the explorer then took the
  -- focus for its list, and the question closed as if cancelled (Brent saw no question). So: wait until the explorer
  -- is done and focused, checking every 20 ms, and ask after about a second whatever the state.
  local ps = M.picker_state(picker)
  if not M.broken and not ps.solution and #ps.candidates > 1 and not ps.asked then
    ps.asked = true
    local tries = 0
    local function ask()
      if picker.closed then
        return
      end
      tries = tries + 1
      if tries < 50 and (picker:is_active() or not picker:is_focused()) then
        return vim.defer_fn(ask, 20)
      end
      M.choose_solution(picker)
    end
    vim.defer_fn(ask, 20)
  end
  if solution_mode(picker) then
    local rows = M.guard("the solution finder", function()
      -- Starts the explorer's follow_file autocmds: they call actions.update, whose find comes back here.
      require("snacks.picker.source.explorer").get_state(picker)
      -- Matches keep their parents only while searching, as the explorer's finder does: with keep_parents on, the
      -- matcher also moves the cursor to the first match when it finishes (snacks.picker.core.matcher on_done), which
      -- would undo every cursor move after a refresh.
      picker.matcher.opts.keep_parents = not ctx.filter:is_empty()
      local state = picker_solution(picker)
      local file = main_file(picker)
      if file and file ~= state.followed then
        state.followed = file
        M.reveal(state, file)
      end
      -- The solution's repository, read in the background; its rows refresh when the status changes.
      if state.git_root == nil then
        state.git_root = Snacks.git.get_root(vim.fs.dirname(state.path)) or false
      end
      if state.git_root then
        M.git_update(state.git_root, function()
          if not picker.closed and solution_mode(picker) then
            picker.list:set_target()
            picker:find()
          end
        end)
      end
      if not ctx.filter:is_empty() then
        -- A search: the whole tree for the matcher, and the projects not read yet read in the background, the results
        -- found again once they are in (the explorer's filter.transform runs the finder only when a search starts or
        -- ends, so typing doesn't come back here).
        M.load_all(state, function()
          if not picker.closed and solution_mode(picker) and not picker:filter():is_empty() then
            picker:find()
          end
        end)
        return M.items(state, marks(), true)
      end
      return M.items(state, marks())
    end)
    if rows then
      return rows
    end
  end
  return require("snacks.picker.source.explorer").explorer(opts, ctx)
end

--- Rows: a file through Snacks' file formatter (its icon, git status and diagnostics); the solution, solution folders,
--- projects and filters drawn here, as they have no file of their own to show.
---@param item snacks.picker.Item
---@param picker snacks.Picker
---@return snacks.picker.Highlight[]
function M.format(item, picker)
  if not item.node then
    return Snacks.picker.format.file(item, picker)
  end
  local ret = M.guard("the solution view's formatter", function()
    ---@cast item utils.solution_view.Row
    if item.kind == "file" and item.file then
      local out = Snacks.picker.format.file(item, picker)
      if item.missing then
        table.insert(out, { " (not on disk)", "DiagnosticError" })
      end
      return out
    end
    local out = {} ---@type snacks.picker.Highlight[]
    if item.parent then
      vim.list_extend(out, Snacks.picker.format.tree(item, picker))
    end
    local icons = picker.opts.icons.files
    local icon, hl
    if item.kind == "project" then
      -- One project icon for every project, coloured as the language's files are: a language icon here reads as a file
      -- (Brent: confusing), and the icon sets know no .vcxproj or .csproj.
      local sample = ({ cpp = "x.cpp", csharp = "x.cs", vb = "x.vb", fsharp = "x.fs" })[item.node.type]
      local _, lang_hl = Snacks.util.icon(sample or "x", "file")
      icon, hl = M.icons.project, sample and lang_hl or "SnacksPickerDirectory"
    elseif item.kind == "solution" then
      icon, hl = Snacks.util.icon(vim.fs.basename(item.file or item.text), "file")
    elseif item.kind == "file" then
      icon, hl = Snacks.util.icon(item.text, "file")
    else
      icon, hl = item.open and icons.dir_open or icons.dir, "SnacksPickerDirectory"
    end
    table.insert(out, { Snacks.picker.util.align(icon or "", 2), hl or "SnacksPickerIcon", virtual = true })
    -- A file here has no path (its warning says why); a project stands out in bold with its label; the rest hold other
    -- rows, drawn as folders are.
    if item.kind == "project" then
      ensure_project_hl()
      table.insert(out, { item.text, "SolutionViewProject" })
      if M.project_suffix ~= "" then
        table.insert(out, { M.project_suffix, "SnacksPickerComment" })
      end
    else
      table.insert(out, { item.text, item.kind == "file" and "SnacksPickerFile" or "SnacksPickerDirectory" })
    end
    if item.warning then
      table.insert(out, { "  " .. item.warning, "DiagnosticWarn" })
    end
    return out
  end)
  return ret or { { item.text } }
end

--- Runs the finder again (the tree after a toggle, a reveal, a changed file) and puts the cursor back: on `id`'s row
--- when given, else where it was.
---@param picker snacks.Picker
---@param id? string row to put the cursor on after the refresh; default: keep it where it is
local function refresh(picker, id)
  -- As snacks.explorer.actions.update does: without a target the list starts again at its first row after a find, and
  -- the move to `id` would be undone.
  picker.list:set_target()
  picker:find {
    on_done = id and function()
      cursor_to(picker, id)
    end or nil,
  }
end

-- Solution-mode actions, by the explorer action name they replace.
local solution_actions = {} ---@type table<string, fun(picker: snacks.Picker, item?: utils.solution_view.Row, action: table)>

-- <CR> and l: open a file in the main window, or open and close a node.
function solution_actions.confirm(picker, item, action)
  if not item then
    return
  elseif not picker:filter():is_empty() then
    -- A search result: as in the file view, the search ends and the row shows in the tree, its parents opened (the
    -- steps of snacks.explorer.actions.update when searching).
    local state = picker_solution(picker)
    local p = item.parent
    while p do
      M.set_open(state, p.id, true)
      p = p.parent
    end
    picker.input:set("", "")
    picker.list.win:focus()
    refresh(picker, item.id)
  elseif item.dir then
    M.toggle(picker_solution(picker), item.id)
    refresh(picker)
  elseif item.file then
    Snacks.picker.actions.jump(picker, item, action)
  else
    vim.notify("Solution view: " .. item.text .. ": " .. (item.warning or "no file to open"), vim.log.levels.WARN)
  end
end

-- h: close the node, or the one holding the row, and go to it.
function solution_actions.explorer_close(picker, item)
  local target = item and ((item.dir and item.open) and item or item.parent)
  if not target then
    return
  end
  M.set_open(picker_solution(picker), target.id, false)
  refresh(picker, target.id)
end

-- Z: close everything below the solution.
function solution_actions.explorer_close_all(picker)
  M.close_all(picker_solution(picker))
  refresh(picker, picker_solution(picker).root.id)
end

-- u: read the solution again (M.state does when the file changed) and redraw.
function solution_actions.explorer_update(picker)
  local state = picker_solution(picker)
  if state.git_root then
    M.git_dirty(state.git_root)
  end
  refresh(picker)
end

-- File-view actions that work on a solution row that has a file: open with the system (o), yank the path (y).
for _, name in ipairs { "explorer_open", "explorer_yank" } do
  solution_actions[name] = function(picker, item, action)
    if item and item.file then
      return require("snacks.explorer.actions").actions[name](picker, item, action)
    end
    vim.notify("Solution view: no file on this row", vim.log.levels.INFO)
  end
end

-- File-view actions with no meaning in the solution view yet (version 2 edits projects).
local NOT_YET = {
  "explorer_add",
  "explorer_add_dotnet",
  "explorer_del",
  "explorer_rename",
  "explorer_copy",
  "explorer_move",
  "explorer_paste",
  "explorer_up",
  "explorer_focus",
  "explorer_git_next",
  "explorer_git_prev",
  "explorer_diagnostic",
}
for _, name in ipairs(NOT_YET) do
  solution_actions[name] = function()
    vim.notify(
      "Solution view: " .. name:gsub("^explorer_", "") .. " isn't in the solution view yet",
      vim.log.levels.INFO
    )
  end
end

--- True, with a note, when the guard has turned the solution view off for the session: S and gs say why nothing
--- happens instead of failing silently or tripping the guard again.
---@return boolean
local function refuse_when_broken()
  if M.broken then
    vim.notify("Solution view: off for this session after an error (see :messages)", vim.log.levels.WARN)
  end
  return M.broken
end

--- Shows the picker in `mode`, remembered for its solution: the file view with the cursor on `target`, or the solution
--- view with `target` (else the main window's file) revealed and the cursor on it.
---@param picker snacks.Picker
---@param mode "file"|"solution"
---@param target? string
local function show(picker, mode, target)
  local ps = M.picker_state(picker)
  ps.mode = mode
  M.remember_mode(assert(ps.solution), mode)
  M.guard("switching views", function()
    -- A search in one view means nothing in the other. Only when there is one: setting the input starts a find of its
    -- own, which would put the cursor back on the first row.
    if not picker:filter():is_empty() then
      picker.input:set("", "")
    end
    if mode == "file" then
      require("snacks.explorer.actions").update(picker, { target = target, refresh = true })
      return
    end
    local state = picker_solution(picker)
    -- The main window's file is followed from now on.
    state.followed = main_file(picker)
    target = target or state.followed
    local id = target and M.reveal(state, target)
    refresh(picker, id or state.root.id)
  end)
  if M.broken then
    ps.mode = "file"
    picker:find()
  end
end

--- Shows an open explorer in `mode`, as S would: the files picker calls it so an open explorer never shows the other
--- view. Only when the explorer shows `solution_path` (in either mode) and isn't in `mode` already. An explorer whose
--- folder had several solutions and none chosen takes the one chosen since, if any.
---@param picker snacks.Picker
---@param mode "file"|"solution"
---@param solution_path string
function M.set_mode(picker, mode, solution_path)
  if M.broken or picker.closed then
    return
  end
  local ps = M.picker_state(picker)
  ps.solution = ps.solution or M.remembered_solution(ps.candidates)
  if ps.solution and ps.solution:lower() == solution_path:lower() and ps.mode ~= mode then
    show(picker, mode)
  end
end

--- Asks which of `candidates` (solutions in one folder) to show, remembers the answer for the folder and passes it to
--- `on_choice`. `shown`, the one shown now, is marked in the list. Cancelled: nothing is remembered or called. The
--- explorer's gs and the files picker's switch both ask through here.
---@param candidates string[]
---@param shown? string
---@param on_choice fun(solution: string)
function M.ask_solution(candidates, shown, on_choice)
  vim.ui.select(candidates, {
    prompt = "Solution for " .. vim.fs.dirname(candidates[1]),
    format_item = function(path)
      return path == shown and (vim.fs.basename(path) .. "  (shown now)") or vim.fs.basename(path)
    end,
  }, function(choice)
    if choice then
      M.remember_solution(choice)
      on_choice(choice)
    end
  end)
end

--- `gs`, and the first time a folder with several solutions is shown: asks which one, remembers it for the folder, and
--- shows it in the solution view. Cancelled: nothing changes.
---@param picker snacks.Picker
function M.choose_solution(picker)
  if refuse_when_broken() then
    return
  end
  local ps = M.picker_state(picker)
  ps.asked = true
  if #ps.candidates == 0 then
    vim.notify("Solution view: no .sln, .slnx or .vcxproj at or above " .. ps.cwd, vim.log.levels.INFO)
    return
  elseif #ps.candidates == 1 then
    vim.notify(
      "Solution view: " .. vim.fs.basename(ps.candidates[1]) .. " is the only solution here",
      vim.log.levels.INFO
    )
    return
  end
  M.ask_solution(ps.candidates, ps.solution, function(choice)
    if picker.closed then
      return
    end
    ps.solution = choice
    show(picker, "solution")
  end)
end

--- `S`: switch between the file view and the solution view, the cursor on the same file when it is in both. In a
--- folder with several solutions and none chosen yet, asks which one first.
---@param picker snacks.Picker
---@param item? snacks.picker.Item
function M.toggle_mode(picker, item)
  if refuse_when_broken() then
    return
  end
  local ps = M.picker_state(picker)
  if not ps.solution then
    if #ps.candidates > 1 then
      return M.choose_solution(picker)
    end
    vim.notify("Solution view: no .sln, .slnx or .vcxproj at or above " .. ps.cwd, vim.log.levels.INFO)
    return
  end
  show(picker, ps.mode == "solution" and "file" or "solution", item and item.file)
end

--- The explorer's actions for `sources.explorer.actions`: each runs Snacks' own in file mode, ours in solution mode.
--- Plus solution_toggle_mode, for the `S` key.
---@return table<string, fun(picker: snacks.Picker, item?: snacks.picker.Item, action: table)>
function M.actions(file_actions)
  local out = {}
  local names = vim.tbl_keys(solution_actions)
  for name in pairs(file_actions or {}) do
    if not solution_actions[name] then
      table.insert(names, name)
    end
  end
  for _, name in ipairs(names) do
    out[name] = function(picker, item, action)
      if solution_mode(picker) and solution_actions[name] then
        local done = M.guard("the solution view's " .. name, solution_actions[name], picker, item, action)
        if not M.broken then
          return done
        end
        picker:find()
        return
      end
      local own = file_actions and file_actions[name]
      if own then
        return own(picker, item, action)
      end
      return require("snacks.explorer.actions").actions[name](picker, item, action)
    end
  end
  out.solution_toggle_mode = function(picker, item)
    M.toggle_mode(picker, item)
  end
  out.solution_choose = function(picker)
    M.choose_solution(picker)
  end
  return out
end

--- Redraws every open explorer in solution mode, its cursor kept.
local function refresh_open()
  for picker in pairs(pickers) do
    if not picker.closed and solution_mode(picker) then
      M.guard("refreshing the solution view", refresh, picker)
    end
  end
end

do
  local group = vim.api.nvim_create_augroup("user_solution_view_marks", { clear = true })
  -- Redraws come in bursts (diagnostics while typing, :wa): one 200 ms after the last, and none in insert mode (the
  -- explorer waits the same way), but one when it ends. A redraw reads again whatever changed: the solution and project
  -- files by their times (M.state, solution.items), an SDK project's folder by a scan.
  local timer, waiting = assert(vim.uv.new_timer()), false
  local function later()
    timer:stop()
    timer:start(
      200,
      0,
      vim.schedule_wrap(function()
        if vim.fn.mode():sub(1, 1) == "i" then
          waiting = true
          return
        end
        refresh_open()
      end)
    )
  end
  -- A save can change git's status, a project file (a .vcxproj, .filters, .sln) or an SDK project's folder (a new file);
  -- so can anything done outside Neovim, Visual Studio editing the project included, caught when the focus comes back.
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(ev)
      M.git_dirty(ev.file)
      later()
    end,
  })
  vim.api.nvim_create_autocmd("FocusGained", {
    group = group,
    callback = function()
      M.git_dirty()
      later()
    end,
  })
  vim.api.nvim_create_autocmd("DiagnosticChanged", { group = group, callback = later })
  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    callback = function()
      if waiting then
        waiting = false
        later()
      end
    end,
  })
end

--- The explorer's config hook: Snacks' own (it sets actions.confirm, among others), then our confirm over it.
---@param opts snacks.picker.Config
---@return snacks.picker.Config
function M.config(opts)
  opts = require("snacks.picker.source.explorer").setup(opts)
  opts.actions = opts.actions or {}
  opts.actions.confirm = M.actions().confirm
  return opts
end

return M
