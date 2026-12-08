-- <leader>ff, g/ and <leader>sw with a solution loaded: every file in the solution, as Visual Studio's Go to File lists
-- them, and grep over those files, instead of only what is under Neovim's current folder. `<A-s>` (insert) or `S`
-- (normal) switches between this solution view and the folder view, Snacks' own files, grep and grep_word pickers. The
-- view is shared with the explorer's (lua/utils/solution_view.lua): each picker opens in the mode last used for that
-- solution, and a switch here moves an open explorer too. Terminal only: Snacks isn't loaded in VSNeo.
-- Spec: https://claude.ai/artifact/7EeirDn5owwdnp3xtetfH2
--
-- Snacks internals used (the rest is its public picker API): picker.title and picker:update_titles(), to count the
-- projects loading in the title; picker.list:set_target(), to keep the cursor when the list refreshes;
-- snacks.picker.source.grep's grep(opts, ctx), the grep finder run with the solution's folders. The test "Snacks
-- internals the files picker uses" in tests/test_solution_files.lua names the one that moved.

local solution = require("utils.solution")
local view = require("utils.solution_view")

---@class utils.solution_files
local M = {}

-- Milliseconds between list refreshes while projects load; the file list fills in at this pace, and once more at the
-- end. Grep waits for the end instead: a refresh would start rg again.
M.refresh_ms = 300

-- Characters of folder arguments grep passes to rg before it searches the folder holding them all instead. Windows
-- caps a command line at 32,767 characters; the rest is room for rg's other arguments.
M.max_args = 30000

---@alias utils.solution_files.Kind "files"|"grep"|"grep_word"

---@class utils.solution_files.KindSpec
---@field source string the solution view's Snacks source
---@field title string the first word of both views' titles
---@field folder fun(opts: table) the folder view: Snacks' own picker
---@field opts? table more options for the solution view

-- The three pickers, each a pair of views. Grep word is grep with its word fixed, as Snacks' grep_word is.
---@type table<utils.solution_files.Kind, utils.solution_files.KindSpec>
local KINDS = {
  files = {
    source = "solution_files",
    title = "Files",
    folder = function(opts)
      Snacks.picker.files(opts)
    end,
  },
  grep = {
    source = "solution_grep",
    title = "Grep",
    folder = function(opts)
      Snacks.picker.grep(opts)
    end,
  },
  grep_word = {
    source = "solution_grep",
    title = "Grep word",
    folder = function(opts)
      Snacks.picker.grep_word(opts)
    end,
    opts = { regex = false, live = false, args = { "--word-regexp" } },
  },
}

---@class utils.solution_files.Item: snacks.picker.finder.Item
---@field file string absolute, as the solution spells it
---@field text string what typing matches: the path relative to the solution's folder, then the projects
---@field project? string the projects that hold the file, ", " between them; nil for a solution item

--- The keys that switch views, for every picker's `win`: `<A-s>` in the input (insert and normal mode), `S` in normal
--- mode. `<C-s>` stays Snacks' split-open.
M.win = {
  input = {
    keys = {
      ["<A-s>"] = { "solution_files_toggle", mode = { "i", "n" }, desc = "Solution / Folder View" },
      ["S"] = { "solution_files_toggle", mode = "n", desc = "Solution / Folder View" },
    },
  },
  list = {
    keys = {
      ["<A-s>"] = { "solution_files_toggle", desc = "Solution / Folder View" },
      ["S"] = { "solution_files_toggle", desc = "Solution / Folder View" },
    },
  },
}

--- `path` relative to `dir`, with "../" for each folder up: a solution in wxWidgets\build\msw lists ../../src/...,
--- and typing then matches the source tree, not the drive and user folders an absolute path starts with. Another
--- drive: `path` itself. Parts compare in lower case: Windows paths ignore case, and a project may spell the
--- solution's folder differently.
---@param dir string
---@param path string
---@return string
local function relative(dir, path)
  local from = vim.split(dir, "/", { trimempty = true })
  local to = vim.split(path, "/", { trimempty = true })
  local same = 0
  while same < #from and same < #to - 1 and from[same + 1]:lower() == to[same + 1]:lower() do
    same = same + 1
  end
  if same == 0 then
    return path
  end
  local parts = {}
  for _ = same + 1, #from do
    table.insert(parts, "..")
  end
  return table.concat(vim.list_extend(parts, to, same + 1), "/")
end

--- The rows: every file with a path in the solution, from the solution items and the projects read so far; one row per
--- file (by its path in lower case), naming every project that holds it. A file whose path couldn't be worked out (a
--- macro, a wildcard) has no path and is left out. Sorted by relative path, ignoring case. With `show_project` false,
--- typing matches the path alone.
---@param state utils.solution_view.State
---@param show_project? boolean default true
---@return utils.solution_files.Item[]
function M.items(state, show_project)
  local dir = vim.fs.dirname(state.path)
  local rows, by_key = {}, {} ---@type { file: string, rel: string, projects: string[] }[], table<string, table>

  ---@param path string
  ---@param project? string
  local function add(path, project)
    local key = path:lower()
    local row = by_key[key]
    if not row then
      row = { file = path, rel = relative(dir, path), projects = {} }
      by_key[key] = row
      rows[#rows + 1] = row
    end
    if project and not vim.tbl_contains(row.projects, project) then
      table.insert(row.projects, project)
    end
  end

  -- solution.items, not the project node's children: it reads a changed project again (cached while unchanged).
  ---@param node utils.solution.Node
  local function visit(node)
    if node.kind == "project" then
      if state.loaded[node.id] then
        for _, item in ipairs(solution.items(node)) do
          for n in solution.walk(item) do
            if n.kind == "file" and n.path then
              add(n.path, node.name)
            end
          end
        end
      end
    elseif node.kind == "file" then
      if node.path then
        add(node.path)
      end
    else
      for _, child in ipairs(node.children) do
        visit(child)
      end
    end
  end
  visit(state.root)

  table.sort(rows, function(a, b)
    return a.rel:lower() < b.rel:lower()
  end)
  return vim.tbl_map(function(row)
    local project = #row.projects > 0 and table.concat(row.projects, ", ") or nil
    return {
      file = row.file,
      project = project,
      text = (show_project ~= false and project) and (row.rel .. " " .. project) or row.rel,
    }
  end, rows)
end

--- The view's name for a title: the folder's last two parts, or the whole path when it is that short.
---@param path string
---@return string
local function short(path)
  local parts = vim.split(vim.fs.normalize(path), "/", { trimempty = true })
  if #parts <= 2 then
    return vim.fn.fnamemodify(path, ":~")
  end
  return "…\\" .. parts[#parts - 1] .. "\\" .. parts[#parts]
end

--- The deepest folder holding all of `dirs`, as the first one spells it; nil when they are on different drives.
---@param dirs string[]
---@return string?
local function common_dir(dirs)
  local common = vim.split(dirs[1], "/", { trimempty = true })
  for i = 2, #dirs do
    local parts = vim.split(dirs[i], "/", { trimempty = true })
    local n = 0
    while n < #common and n < #parts and common[n + 1]:lower() == parts[n + 1]:lower() do
      n = n + 1
    end
    common = vim.list_slice(common, 1, n)
  end
  if #common == 0 then
    return nil
  end
  -- "D:" alone is the drive's current folder to Windows, not its root.
  return #common == 1 and common[1] .. "/" or table.concat(common, "/")
end

---@class utils.solution_files.Search
---@field dirs string[] rg's path arguments
---@field recursive boolean false: only the files directly in each folder (--max-depth=1)
---@field note? string why the search differs from the solution's folders, for the title
---@field listed table<string, boolean> the solution's files, normalized and in lower case

--- What grep searches: the folders holding the solution's files, each one level deep (rg gets folders, not files: the
--- files of wx_vc17 would take 157,840 characters of arguments, its 50 folders 3,576). Matches in files the solution
--- doesn't list are dropped by M.keep with `listed`. Folders whose arguments pass M.max_args: the folder holding them
--- all, searched whole; on several drives there is none, so the folders that fit.
---@param state utils.solution_view.State
---@return utils.solution_files.Search
function M.search_dirs(state)
  local listed, dirs, seen, length = {}, {}, {}, 0
  for _, item in ipairs(M.items(state, false)) do
    listed[item.file:lower()] = true
    local dir = vim.fs.dirname(item.file)
    if not seen[dir:lower()] then
      seen[dir:lower()] = true
      dirs[#dirs + 1] = dir
      -- The folder, its quotes and a space.
      length = length + #dir + 3
    end
  end
  if length <= M.max_args then
    return { dirs = dirs, recursive = false, listed = listed }
  end
  local common = common_dir(dirs)
  if common then
    return {
      dirs = { common },
      recursive = true,
      note = ("Whole tree: %s, too many folders to list"):format(short(common)),
      listed = listed,
    }
  end
  local fit, used = {}, 0
  for _, dir in ipairs(dirs) do
    if used + #dir + 3 > M.max_args then
      break
    end
    fit[#fit + 1] = dir
    used = used + #dir + 3
  end
  return {
    dirs = fit,
    recursive = false,
    note = ("Searching %d of %d folders"):format(#fit, #dirs),
    listed = listed,
  }
end

--- The solution's projects: how many, and how many are read.
---@param state utils.solution_view.State
---@return integer total, integer loaded
local function progress(state)
  local total, loaded = 0, 0
  ---@param node utils.solution.Node
  local function visit(node)
    if node.kind == "project" then
      total = total + 1
      loaded = loaded + (state.loaded[node.id] and 1 or 0)
      return
    end
    for _, child in ipairs(node.children) do
      visit(child)
    end
  end
  visit(state.root)
  return total, loaded
end

-- The state each picker is loading projects for, so a refresh doesn't start (or join) the load again.
---@type table<snacks.Picker, utils.solution_view.State>
local loads = setmetatable({}, { __mode = "k" })

-- Each grep picker's search, kept while its state is the same: typing runs the finder on every key in live grep.
---@type table<snacks.Picker, { state: utils.solution_view.State, search: utils.solution_files.Search }>
local searches = setmetatable({}, { __mode = "k" })

--- Runs the finder again, the cursor kept on its row (as the explorer's refresh does: without a target, the list starts
--- again at its first row).
---@param picker snacks.Picker
local function refresh(picker)
  if picker.closed then
    return
  end
  picker.list:set_target()
  picker:find()
end

--- Reads the projects not read yet in the background (view.load_all), refreshing the list once at the end and, with
--- `slices`, every M.refresh_ms meanwhile.
---@param picker snacks.Picker
---@param state utils.solution_view.State
---@param slices boolean
local function load(picker, state, slices)
  if loads[picker] == state then
    return
  end
  loads[picker] = state
  local last = vim.uv.now()
  view.load_all(state, function()
    refresh(picker)
  end, slices and function()
    if vim.uv.now() - last >= M.refresh_ms then
      last = vim.uv.now()
      refresh(picker)
    end
  end or nil)
end

--- Puts the loading count ("Loading 42/130 projects"), else `note`, in the picker's title after its base.
--- picker.title and update_titles() are Snacks internals (snacks.picker.core.picker): Snacks has no public way to
--- change a title after the picker opens. Scheduled, as the finder can run inside Snacks' async task.
---@param picker snacks.Picker
---@param state utils.solution_view.State
---@param note? string
local function set_title(picker, state, note)
  local total, loaded = progress(state)
  local base = picker.opts.title or "Files"
  local extra = loaded < total and ("Loading %d/%d projects"):format(loaded, total) or note
  local title = extra and (base .. "  " .. extra) or base
  if picker.title == title then
    return
  end
  picker.title = title
  vim.schedule(function()
    if not picker.closed then
      pcall(picker.update_titles, picker)
    end
  end)
end

--- The solution's state for a picker, or nil after a note when the solution can't be read.
---@param opts { solution: string }
---@return utils.solution_view.State?
local function picker_state(opts)
  local state, err = view.state(opts.solution)
  if not state then
    vim.notify("Solution files: " .. tostring(err), vim.log.levels.WARN)
  end
  return state
end

--- The files view's finder (source `solution_files`): the rows of M.items for `opts.solution`, starting the load of
--- the projects not read yet.
---@param opts snacks.picker.Config|{ solution: string, show_project?: boolean }
---@param ctx snacks.picker.finder.ctx
---@return utils.solution_files.Item[]
function M.finder(opts, ctx)
  local state = picker_state(opts)
  if not state then
    return {}
  end
  load(ctx.picker, state, true)
  set_title(ctx.picker, state)
  return M.items(state, opts.show_project)
end

--- The grep view's finder (source `solution_grep`): nothing until every project is read (the title counts them), then
--- Snacks' grep over M.search_dirs' folders. M.keep, the source's transform, drops what the solution doesn't list.
---@param opts snacks.picker.grep.Config|{ solution: string }
---@param ctx snacks.picker.finder.ctx
---@return snacks.picker.finder.result
function M.grep_finder(opts, ctx)
  local picker = ctx.picker
  local state = picker_state(opts)
  if not state then
    return {}
  end
  load(picker, state, false)
  local total, loaded = progress(state)
  if loaded < total then
    set_title(picker, state)
    return {}
  end
  local cached = searches[picker]
  if not (cached and cached.state == state) then
    cached = { state = state, search = M.search_dirs(state) }
    searches[picker] = cached
  end
  local search = cached.search
  set_title(picker, state, search.note)
  local grep_opts = {}
  for k, v in pairs(opts) do
    grep_opts[k] = v
  end
  grep_opts.dirs = search.dirs
  grep_opts.args = vim.list_extend(vim.deepcopy(opts.args or {}), search.recursive and {} or { "--max-depth=1" })
  return require("snacks.picker.source.grep").grep(grep_opts, ctx)
end

--- The grep view's transform: false, which drops the match, when its file isn't one the solution lists.
---@param item snacks.picker.finder.Item
---@param ctx snacks.picker.finder.ctx
---@return false?
function M.keep(item, ctx)
  local cached = searches[ctx.picker]
  if not (cached and item.file and cached.search.listed[vim.fs.normalize(item.file):lower()]) then
    return false
  end
end

--- A files row: Snacks' file formatter (icon, path relative to the solution's folder), then the project names dimmed,
--- unless the source's `show_project` is false.
---@param item utils.solution_files.Item
---@param picker snacks.Picker
---@return snacks.picker.Highlight[]
function M.format(item, picker)
  local ret = Snacks.picker.format.file(item, picker)
  if picker.opts.show_project ~= false and item.project then
    table.insert(ret, { "  " .. item.project, "SnacksPickerComment" })
  end
  return ret
end

---@class utils.solution_files.Typed
---@field pattern? string what the matcher filters with
---@field search? string what the finder searches (live grep's typed text, grep word's word)

--- Opens the solution view of `kind`.
---@param kind utils.solution_files.Kind
---@param solution_path string
---@param typed? utils.solution_files.Typed
local function open_solution(kind, solution_path, typed)
  typed = typed or {}
  local spec = KINDS[kind]
  Snacks.picker.pick(
    spec.source,
    vim.tbl_extend("force", vim.deepcopy(spec.opts or {}), {
      solution = solution_path,
      solution_kind = kind,
      -- Rows show their paths relative to this folder.
      cwd = vim.fs.dirname(solution_path),
      title = ("%s (solution: %s)"):format(spec.title, vim.fs.basename(solution_path)),
      pattern = typed.pattern,
      search = typed.search,
    })
  )
end

--- Opens the folder view of `kind`: Snacks' own picker in Neovim's current folder, with the switch keys. Titled with
--- the view only when the folder has a solution to switch to.
---@param kind utils.solution_files.Kind
---@param candidates string[] the folder's solutions
---@param typed? utils.solution_files.Typed
local function open_folder(kind, candidates, typed)
  typed = typed or {}
  local spec = KINDS[kind]
  spec.folder {
    solution_kind = kind,
    title = #candidates > 0 and ("%s (folder: %s)"):format(spec.title, short(vim.fn.getcwd())) or nil,
    pattern = typed.pattern,
    search = typed.search,
    win = M.win,
    actions = M.actions,
  }
end

--- Remembers `mode` for the solution and moves every open explorer showing it to that mode.
---@param solution_path string
---@param mode "file"|"solution"
local function share_mode(solution_path, mode)
  view.remember_mode(solution_path, mode)
  for _, explorer in ipairs(Snacks.picker.get { source = "explorer" }) do
    view.set_mode(explorer, mode, solution_path)
  end
end

--- `<A-s>` and `S`: closes this view and opens the other of the same kind with what was typed (the matcher's pattern
--- and the finder's search: live grep types into the search). To the solution view: the solution found for Neovim's
--- current folder, asked for first when the folder has several and none is chosen; with no solution, a note and
--- nothing else.
---@param picker snacks.Picker
function M.toggle(picker)
  local filter = picker:filter()
  local typed = { pattern = filter.pattern, search = filter.search }
  local kind = picker.opts.solution_kind or "files"
  if picker.opts.solution then
    local solution_path = picker.opts.solution
    share_mode(solution_path, "file")
    picker:close()
    -- After the close is done, so the new picker doesn't open into the old one's windows.
    vim.schedule(function()
      open_folder(kind, { solution_path }, typed)
    end)
    return
  end
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  local candidates, solution_path = view.solution_for_cwd(cwd)
  local function go(path)
    share_mode(path, "solution")
    picker:close()
    vim.schedule(function()
      open_solution(kind, path, typed)
    end)
  end
  if solution_path then
    go(solution_path)
  elseif #candidates > 1 then
    view.ask_solution(candidates, nil, go)
  else
    vim.notify("Solution view: no .sln, .slnx or .vcxproj at or above " .. cwd, vim.log.levels.INFO)
  end
end

--- The actions every view adds, for their `actions`.
M.actions = {
  solution_files_toggle = function(picker)
    M.toggle(picker)
  end,
}

--- Opens a picker of `kind`: the solution view when Neovim's current folder has a solution (the only one, or the one
--- chosen for the folder) last shown in solution mode, or never shown; otherwise the folder view.
---@param kind utils.solution_files.Kind
---@param typed? utils.solution_files.Typed
function M.open(kind, typed)
  local candidates, solution_path = view.solution_for_cwd(vim.fs.normalize(vim.fn.getcwd()))
  if solution_path and (view.remembered_mode(solution_path) or "solution") == "solution" then
    return open_solution(kind, solution_path, typed)
  end
  open_folder(kind, candidates, typed)
end

--- `<leader>ff`: the solution's files, or Snacks' files picker (M.open).
function M.files()
  M.open("files")
end

--- `g/`: grep in the solution's files, or Snacks' grep (M.open).
function M.grep()
  M.open("grep")
end

--- `<leader>sw`: the word under the cursor, as a whole word and fixed text, in the solution's files or with Snacks'
--- grep_word (M.open). Taken now, so a switch keeps this word rather than the one under the cursor in the picker.
function M.grep_word()
  M.open("grep_word", { search = vim.fn.expand("<cword>") })
end

return M
