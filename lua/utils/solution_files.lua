-- <leader>ff with a solution loaded: every file in the solution, as Visual Studio's Go to File lists them, instead of
-- only the files under Neovim's current folder. `<A-s>` (insert) or `S` (normal) switches between this solution view
-- and the folder view, Snacks' own files picker. The view is shared with the explorer's (lua/utils/solution_view.lua):
-- each picker opens in the mode the explorer last showed for that solution, and a switch here moves an open explorer
-- too. Terminal only: Snacks isn't loaded in VSNeo.
-- Spec: https://claude.ai/artifact/7EeirDn5owwdnp3xtetfH2
--
-- Snacks internals used (the rest is its public picker API): picker.title and picker:update_titles(), to count the
-- projects loading in the title; picker.list:set_target(), to keep the cursor when the list refreshes. The test
-- "Snacks internals the files picker uses" in tests/test_solution_files.lua names the one that moved.

local solution = require("utils.solution")
local view = require("utils.solution_view")

---@class utils.solution_files
local M = {}

-- Milliseconds between list refreshes while projects load; the list fills in at this pace, and once more at the end.
M.refresh_ms = 300

---@class utils.solution_files.Item: snacks.picker.finder.Item
---@field file string absolute, as the solution spells it
---@field text string what typing matches: the path relative to the solution's folder, then the projects
---@field project? string the projects that hold the file, ", " between them; nil for a solution item

--- The keys that switch views, for both pickers' `win`: `<A-s>` in the input (insert and normal mode), `S` in normal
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

--- Reads the projects not read yet in the background (view.load_all), refreshing the list every M.refresh_ms and once
--- at the end.
---@param picker snacks.Picker
---@param state utils.solution_view.State
local function load(picker, state)
  if loads[picker] == state then
    return
  end
  loads[picker] = state
  local last = vim.uv.now()
  view.load_all(state, function()
    refresh(picker)
  end, function()
    if vim.uv.now() - last >= M.refresh_ms then
      last = vim.uv.now()
      refresh(picker)
    end
  end)
end

--- Puts the loading count in the picker's title ("Loading 42/130 projects") until every project is read.
--- picker.title and update_titles() are Snacks internals (snacks.picker.core.picker): Snacks has no public way to
--- change a title after the picker opens. Scheduled, as the finder can run inside Snacks' async task.
---@param picker snacks.Picker
---@param state utils.solution_view.State
local function set_title(picker, state)
  local total, loaded = progress(state)
  local base = picker.opts.title or "Files"
  local title = loaded < total and ("%s  Loading %d/%d projects"):format(base, loaded, total) or base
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

--- The solution view's finder (source `solution_files`): the rows of M.items for `opts.solution`, starting the load of
--- the projects not read yet.
---@param opts snacks.picker.Config|{ solution: string, show_project?: boolean }
---@param ctx snacks.picker.finder.ctx
---@return utils.solution_files.Item[]
function M.finder(opts, ctx)
  local state, err = view.state(opts.solution)
  if not state then
    vim.notify("Solution files: " .. tostring(err), vim.log.levels.WARN)
    return {}
  end
  load(ctx.picker, state)
  set_title(ctx.picker, state)
  return M.items(state, opts.show_project)
end

--- A row: Snacks' file formatter (icon, path relative to the solution's folder), then the project names dimmed, unless
--- the source's `show_project` is false.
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

--- The view's name for a title: the solution's file name, or the folder's last two parts.
---@param path string
---@return string
local function short(path)
  local parts = vim.split(vim.fs.normalize(path), "/", { trimempty = true })
  if #parts <= 2 then
    return vim.fn.fnamemodify(path, ":~")
  end
  return "…\\" .. parts[#parts - 1] .. "\\" .. parts[#parts]
end

--- Opens the solution view.
---@param solution_path string
---@param pattern? string the text typed so far
local function open_solution(solution_path, pattern)
  Snacks.picker.pick("solution_files", {
    solution = solution_path,
    -- Rows show their paths relative to this folder.
    cwd = vim.fs.dirname(solution_path),
    title = ("Files (solution: %s)"):format(vim.fs.basename(solution_path)),
    pattern = pattern,
  })
end

--- Opens the folder view: Snacks' files picker in Neovim's current folder, with the switch keys. Titled with the view
--- only when the folder has a solution to switch to.
---@param candidates string[] the folder's solutions
---@param pattern? string the text typed so far
local function open_folder(candidates, pattern)
  local cwd = vim.fn.getcwd()
  Snacks.picker.files {
    title = #candidates > 0 and ("Files (folder: %s)"):format(short(cwd)) or nil,
    pattern = pattern,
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

--- `<A-s>` and `S`: closes this view and opens the other with the text typed so far. To the solution view: the
--- solution found for Neovim's current folder, asked for first when the folder has several and none is chosen; with no
--- solution, a note and nothing else.
---@param picker snacks.Picker
function M.toggle(picker)
  local pattern = picker:filter().pattern
  if picker.opts.source == "solution_files" then
    local solution_path = picker.opts.solution
    share_mode(solution_path, "file")
    picker:close()
    -- After the close is done, so the new picker doesn't open into the old one's windows.
    vim.schedule(function()
      open_folder({ solution_path }, pattern)
    end)
    return
  end
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  local candidates, solution_path = view.solution_for_cwd(cwd)
  local function go(path)
    share_mode(path, "solution")
    picker:close()
    vim.schedule(function()
      open_solution(path, pattern)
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

--- The actions both views add, for their `actions`.
M.actions = {
  solution_files_toggle = function(picker)
    M.toggle(picker)
  end,
}

--- `<leader>ff`: the solution view when Neovim's current folder has a solution (the only one, or the one chosen for
--- the folder) last shown in solution mode, or never shown; otherwise the folder view.
function M.files()
  local candidates, solution_path = view.solution_for_cwd(vim.fs.normalize(vim.fn.getcwd()))
  if solution_path and (view.remembered_mode(solution_path) or "solution") == "solution" then
    return open_solution(solution_path)
  end
  open_folder(candidates)
end

return M
