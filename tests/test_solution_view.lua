-- The solution view's finder data (lua/utils/solution_view.lua): the rows for the picker in Solution Explorer's order,
-- open and closed nodes, and opening the way to a file. No window: the rows are checked as data, on the fixture
-- solution (tests/fixtures/solution/).
local solution = require("utils.solution")
local view = require("utils.solution_view")

local eq = MiniTest.expect.equality

local fixtures = vim.fs.normalize(vim.fn.getcwd()) .. "/tests/fixtures/solution"

local dir
local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      view.reset()
      dir = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(dir, "p")
    end,
    post_case = function()
      vim.fn.delete(dir, "rf")
    end,
  },
}

--- The rows as the tree shows them: two spaces per level, "-" before an open row, "+" before a closed one.
---@param rows utils.solution_view.Row[]
---@return string[]
local function outline(rows)
  return vim.tbl_map(function(row)
    local depth, p = 0, row.parent
    while p do
      depth, p = depth + 1, p.parent
    end
    local mark = row.dir and (row.open and "- " or "+ ") or "  "
    return ("  "):rep(depth) .. mark .. row.text
  end, rows)
end

---@param rows utils.solution_view.Row[]
---@param text string
---@return utils.solution_view.Row?
local function row(rows, text)
  for _, r in ipairs(rows) do
    if r.text == text then
      return r
    end
  end
end

---@return utils.solution_view.State
local function app()
  return assert(view.state(fixtures .. "/App.sln"))
end

T["at first only the solution is open; solution folders come before projects, each by name"] = function()
  local rows = view.items(app())
  eq(outline(rows), {
    "- App.sln",
    "  + Libraries",
    "  + Solution Items",
    "  + App",
    "  + Tool",
  })
  eq(
    vim.tbl_map(function(r)
      return r.last
    end, rows),
    { true, false, false, false, true }
  )
  eq(row(rows, "App").file, fixtures .. "/src/App/App.vcxproj")
end

T["opening a folder and a project: filters first, then files, by name; parents link rows"] = function()
  local state = app()
  view.toggle(state, "folder:6A1E5B10-00F1-4C2A-9F00-0000000000F1")
  view.toggle(state, "project:" .. (fixtures .. "/src/App/App.vcxproj"):lower())
  local rows = view.items(state)
  eq(outline(rows), {
    "- App.sln",
    "  - Libraries",
    "    + Core Libraries",
    "    + Utils",
    "  + Solution Items",
    "  - App",
    "    + Empty",
    "    + Header Files",
    "    + Source Files",
    "    + Third Party",
    "      $(GeneratedDir)version.cpp",
    "      app.rc",
    "      assets\\*.png",
    "      notes.txt",
    "      readme first.md",
    "  + Tool",
  })
  eq(row(rows, "Utils").parent == row(rows, "Libraries"), true)
  eq(row(rows, "readme first.md").last, true)
  -- The fixture lists files it doesn't have; one whose path is unknown is a warning, not missing.
  eq(row(rows, "app.rc").missing, true)
  eq(row(rows, "$(GeneratedDir)version.cpp").missing, nil)
  eq(row(rows, "$(GeneratedDir)version.cpp").warning, "$(GeneratedDir) isn't defined in the project")
end

T["reveal opens the project and filters holding a file, whatever the path's case"] = function()
  local state = app()
  local id = view.reveal(state, (fixtures .. "/src/App/net/SOCKET.H"):upper())
  eq(
    id,
    "project:"
      .. (fixtures .. "/src/App/App.vcxproj"):lower()
      .. "|file:"
      .. (fixtures .. "/src/App/net/socket.h"):lower()
  )
  local lines = outline(view.items(state))
  eq(vim.list_slice(lines, 1, 9), {
    "- App.sln",
    "  + Libraries",
    "  + Solution Items",
    "  - App",
    "    + Empty",
    "    + Header Files",
    "    - Source Files",
    "      - Net",
    "          socket.cpp",
  })
  eq(lines[10], "          socket.h")
end

T["reveal opens nested solution folders, and finds solution items and project files"] = function()
  local state = app()
  eq(view.reveal(state, fixtures .. "/src/Core/include/core/engine.h") ~= nil, true)
  local lines = outline(view.items(state))
  eq(vim.list_slice(lines, 1, 7), {
    "- App.sln",
    "  - Libraries",
    "    - Core Libraries",
    "      - Core",
    "        - Header Files",
    "            engine.h",
    "            pch.h",
  })
  view.close_all(state)
  eq(view.reveal(state, fixtures .. "/docs/README.md"), "file:" .. (fixtures .. "/docs/README.md"):lower())
  eq(
    view.reveal(state, fixtures .. "/tools/Tool/Tool.csproj"),
    "project:" .. (fixtures .. "/tools/Tool/Tool.csproj"):lower()
  )
  eq(outline(view.items(state)), {
    "- App.sln",
    "  + Libraries",
    "  - Solution Items",
    "      .editorconfig",
    "      README.md",
    "  + App",
    "  + Tool",
  })
end

T["reveal of a file no project lists changes nothing"] = function()
  local state = app()
  eq(view.reveal(state, fixtures .. "/src/App/elsewhere.cpp"), nil)
  eq(state.open, {})
end

T["may_contain: only projects that mention the file's name are read"] = function()
  local root = assert(solution.read(fixtures .. "/App.sln"))
  local projects = {}
  for _, p in ipairs(solution.projects(fixtures .. "/App.sln")) do
    projects[p.name] = p
  end
  eq(solution.may_contain(projects.App, fixtures .. "/src/App/net/socket.h"), true)
  eq(solution.may_contain(projects.Core, fixtures .. "/src/App/net/socket.h"), false)
  -- A whole path part only: "in.cpp" is inside main.cpp's name, not a file of App.
  eq(solution.may_contain(projects.App, fixtures .. "/src/App/in.cpp"), false)
  -- After a property: $(ThirdParty)fmt\format.cc.
  eq(solution.may_contain(projects.App, fixtures .. "/third_party/fmt/format.cc"), true)
  -- An SDK project's files are its folder's.
  eq(solution.may_contain(projects.Tool, fixtures .. "/tools/Tool/Anything.cs"), true)
  eq(root ~= nil, true)
end

T["closing the solution leaves one row; close_all reopens only the solution"] = function()
  local state = app()
  view.reveal(state, fixtures .. "/src/App/main.cpp")
  view.set_open(state, state.root.id, false)
  eq(outline(view.items(state)), { "+ App.sln" })
  view.close_all(state)
  eq(#view.items(state), 5)
end

T["a changed solution file is read again, and open nodes stay open"] = function()
  local sln = dir .. "/S.sln"
  local lines = {
    'Project("{2150E333-8FDC-42A3-9474-1A3956D46DE8}") = "Group", "Group", "{00000000-0000-0000-0000-0000000000F1}"',
    "EndProject",
    'Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "A", "A\\A.vcxproj", "{00000000-0000-0000-0000-00000000000A}"',
    "EndProject",
    "Global",
    "\tGlobalSection(NestedProjects) = preSolution",
    "\t\t{00000000-0000-0000-0000-00000000000A} = {00000000-0000-0000-0000-0000000000F1}",
    "\tEndGlobalSection",
    "EndGlobal",
  }
  vim.fn.writefile(lines, sln)
  local state = assert(view.state(sln))
  view.toggle(state, "folder:00000000-0000-0000-0000-0000000000F1")
  eq(outline(view.items(state)), { "- S.sln", "  - Group", "    + A" })

  table.insert(
    lines,
    3,
    'Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "B", "B\\B.vcxproj", "{00000000-0000-0000-0000-00000000000B}"'
  )
  table.insert(lines, 4, "EndProject")
  vim.fn.writefile(lines, sln)
  local later = os.time() + 5
  vim.uv.fs_utime(sln, later, later)
  eq(outline(view.items(assert(view.state(sln)))), { "- S.sln", "  - Group", "    + A", "  + B" })
end

T["search"] = MiniTest.new_set()

T["search"]["the whole tree, projects not read yet empty until load_all has read them"] = function()
  local state = app()
  eq(outline(view.items(state, nil, true)), {
    "- App.sln",
    "  - Libraries",
    "    - Core Libraries",
    "      - Core",
    "    - Utils",
    "  - Solution Items",
    "      .editorconfig",
    "      README.md",
    "  - App",
    "  - Tool",
  })
  -- A slice of 0 ms still reads one project at a time, and finishes.
  local saved = view.load_slice_ms
  view.load_slice_ms = 0
  local done = false
  view.load_all(state, function()
    done = true
  end)
  eq(done, false)
  vim.wait(2000, function()
    return done
  end, 10)
  view.load_slice_ms = saved
  eq(done, true)
  local lines = outline(view.items(state, nil, true))
  eq(vim.tbl_contains(lines, "          socket.h"), true)
  eq(vim.tbl_contains(lines, "        - Header Files"), true)
  -- Loading again has nothing left to do and calls nothing.
  local again = false
  view.load_all(state, function()
    again = true
  end)
  vim.wait(50)
  eq(again, false)
end

T["search"]["a second load_all while one runs joins it: both callbacks run, slices are reported"] = function()
  local state = app()
  local saved = view.load_slice_ms
  view.load_slice_ms = 0
  local done, slices = {}, 0
  view.load_all(state, function()
    table.insert(done, "first")
  end)
  view.load_all(state, function()
    table.insert(done, "second")
  end, function()
    slices = slices + 1
  end)
  vim.wait(2000, function()
    return #done == 2
  end, 10)
  view.load_slice_ms = saved
  eq(done, { "first", "second" })
  -- Four projects, one per slice at 0 ms: three slices before the last, which ends the load instead.
  eq(slices, 3)
  eq(state.loading, nil)
end

T["marks"] = MiniTest.new_set()

T["marks"]["git status -z: files, folders, and a rename's old path skipped"] = function()
  local out = table.concat({
    " M src/a.cpp",
    "?? new/",
    "!! bin/",
    "R  b c.cpp",
    "ab cd.cpp", -- the rename's old path: must not read as status "ab"
    "A  added.h",
    "",
  }, "\0")
  local files, dirs = view.parse_git_status("C:/Repo", out)
  eq(files, { ["c:/repo/src/a.cpp"] = " M", ["c:/repo/b c.cpp"] = "R ", ["c:/repo/added.h"] = "A " })
  eq(dirs, { { prefix = "c:/repo/new/", status = "??" }, { prefix = "c:/repo/bin/", status = "!!" } })
end

T["marks"]["file rows carry git status, ignored and the worst diagnostic"] = function()
  local state = app()
  view.reveal(state, fixtures .. "/src/App/net/socket.h")
  local socket = (fixtures .. "/src/App/net/socket.h"):lower()
  local rows = view.items(state, {
    status = function(key)
      return ({ [socket] = " M", [(fixtures .. "/src/App/net/socket.cpp"):lower()] = "!!" })[key]
    end,
    severity = { [socket] = vim.diagnostic.severity.ERROR },
  })
  eq({ row(rows, "socket.h").status, row(rows, "socket.h").severity, row(rows, "socket.h").ignored }, { " M", 1, nil })
  eq({ row(rows, "socket.cpp").status, row(rows, "socket.cpp").ignored }, { "!!", true })
  -- Rows that aren't files get none.
  eq(row(rows, "Net").status, nil)
end

T["marks"]["a real repository: modified, untracked in a new folder, ignored"] = function()
  local function git(...)
    local r = vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", ... }, { cwd = dir, text = true }):wait()
    assert(r.code == 0, r.stderr)
  end
  vim.fn.writefile({ "int a;" }, dir .. "/a.cpp")
  vim.fn.writefile({ "bin/" }, dir .. "/.gitignore")
  git("init", "-q")
  git("add", ".")
  git("commit", "-q", "-m", "init")
  vim.fn.writefile({ "int a = 1;" }, dir .. "/a.cpp")
  vim.fn.mkdir(dir .. "/new", "p")
  vim.fn.writefile({ "" }, dir .. "/new/b.cpp")
  vim.fn.mkdir(dir .. "/bin", "p")
  vim.fn.writefile({ "" }, dir .. "/bin/out.obj")

  local changed = false
  view.git_update(dir, function()
    changed = true
  end)
  vim.wait(5000, function()
    return changed
  end, 20)
  eq(changed, true)
  eq(view.git_status_of((dir .. "/a.cpp"):lower()), " M")
  eq(view.git_status_of((dir .. "/new/b.cpp"):lower()), "??")
  eq(view.git_status_of((dir .. "/bin/out.obj"):lower()), "!!")
  eq(view.git_status_of((dir .. "/.gitignore"):lower()), nil)
end

-- In the explorer: a child Neovim with the whole config ------------------------------------------------------------

local H = dofile("tests/helpers.lua")

T["explorer"] = MiniTest.new_set()

--- A solution with one project whose files exist, in `root`: S.sln, A/A.vcxproj (main.cpp, util.h), and other.txt
--- beside the solution, in no project.
---@param root string
local function make_solution(root)
  vim.fn.mkdir(root .. "/A", "p")
  vim.fn.writefile({
    'Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "A", "A\\A.vcxproj", "{00000000-0000-0000-0000-00000000000A}"',
    "EndProject",
  }, root .. "/S.sln")
  vim.fn.writefile({
    "<Project><ItemGroup>",
    '<ClCompile Include="main.cpp" /><ClInclude Include="util.h" />',
    "</ItemGroup></Project>",
  }, root .. "/A/A.vcxproj")
  vim.fn.writefile({ "int main() {}" }, root .. "/A/main.cpp")
  vim.fn.writefile({ "#pragma once" }, root .. "/A/util.h")
  vim.fn.writefile({ "" }, root .. "/other.txt")
end

--- Starts the child in `root` with `file` open and the explorer showing; the mode store in the temp folder.
---@param child MiniTest.child
---@param root string
---@param file string
local function open_explorer(child, root, file)
  H.start(child)
  child.lua(
    [[
    local root, file, store = ...
    require("utils.solution_view").store_file = store
    vim.cmd.cd(root)
    vim.cmd.edit(file)
    Snacks.explorer()
    _G.ex = function() return Snacks.picker.get({ source = "explorer" })[1] end
    -- Rows once the finder has run (the picker fills its list asynchronously).
    _G.rows = function()
      vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)
      vim.wait(100)
      local out = {}
      for item in ex():iter() do
        table.insert(out, item.node and item.text or vim.fs.basename(item.file))
      end
      return out
    end
    _G.current = function()
      local item = ex():current()
      return item and (item.node and item.text or vim.fs.basename(item.file))
    end
  ]],
    { root, file, root .. "/state/solution-view.json" }
  )
end

T["explorer"]["a solution opens in the solution view, the current file revealed; S switches and back"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "Resource Files", "Source Files", "main.cpp" })

  -- The cursor to main.cpp, then S: the file view, on the same file.
  child.lua([[
    for item, idx in ex():iter() do if item.text == "main.cpp" then ex().list:view(idx) end end
    ex():action("solution_toggle_mode")
  ]])
  local rows = child.lua_get("rows()")
  eq(vim.tbl_contains(rows, "other.txt"), true)
  eq(child.lua_get("current()"), "main.cpp")

  -- And back, still on main.cpp; the mode is remembered for the solution.
  child.lua('ex():action("solution_toggle_mode")')
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "Resource Files", "Source Files", "main.cpp" })
  eq(child.lua_get("current()"), "main.cpp")
  eq(child.lua_get('require("utils.solution_view").remembered_mode(...)', { dir .. "/S.sln" }), "solution")
  child.stop()
end

T["explorer"]["a project row: the project icon, its name in bold folder colour, and (Project)"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  child.lua_get("rows()")
  local drawn = child.lua([[
    local view = require("utils.solution_view")
    for item in ex():iter() do
      if item.kind == "project" then
        local segments = view.format(item, ex())
        local texts = {}
        for _, s in ipairs(segments) do table.insert(texts, { s[1], s[2] }) end
        local project = vim.api.nvim_get_hl(0, { name = "SolutionViewProject" })
        local dir_hl = vim.api.nvim_get_hl(0, { name = "SnacksPickerDirectory", link = false })
        return { texts = texts, bold = project.bold, same_fg = project.fg == dir_hl.fg }
      end
    end
  ]])
  child.stop()
  local last = #drawn.texts
  eq(drawn.texts[last - 2][1], require("utils.solution_view").icons.project)
  eq(drawn.texts[last - 1], { "A", "SolutionViewProject" })
  eq(drawn.texts[last], { " (Project)", "SnacksPickerComment" })
  eq(drawn.bold, true)
  eq(drawn.same_fg, true)
end

T["explorer"]["confirm opens and closes a filter; h closes the node holding the row"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  child.lua_get("rows()")
  child.lua([[
    for item, idx in ex():iter() do if item.text == "Header Files" then ex().list:view(idx) end end
    ex():action("confirm")
  ]])
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "util.h", "Resource Files", "Source Files", "main.cpp" })
  child.lua([[
    for item, idx in ex():iter() do if item.text == "util.h" then ex().list:view(idx) end end
    ex():action("explorer_close")
  ]])
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "Resource Files", "Source Files", "main.cpp" })
  eq(child.lua_get("current()"), "Header Files")
  -- A file-view action with no meaning here says so, and changes nothing.
  child.lua('ex():action("explorer_add")')
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "Resource Files", "Source Files", "main.cpp" })
  child.stop()
end

T["explorer"]["no solution: the file view as before, and S says why it can't switch"] = function()
  vim.fn.writefile({ "x" }, dir .. "/plain.txt")
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/plain.txt")
  eq(child.lua_get("rows()"), { vim.fs.basename(dir), "plain.txt" })
  child.lua([[
    _G.notes = {}
    vim.notify = function(m) table.insert(notes, m) end
    ex():action("solution_toggle_mode")
  ]])
  eq(child.lua_get("notes")[1]:match("^Solution view: no %.sln, %.slnx or %.vcxproj at or above") ~= nil, true)
  child.stop()
end

T["explorer"]["a Snacks internal gone: one warning, and the explorer works in the file view"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  H.start(child)
  child.lua([[
    _G.notes = {}
    vim.notify = function(m) table.insert(notes, m) end
    -- As if a Snacks update had changed it in a way only the solution view's use breaks on (removing it outright
    -- would break Snacks' own file view too, which calls it).
    local explorer = require("snacks.picker.source.explorer")
    local get_state = explorer.get_state
    explorer.get_state = function(p)
      if debug.traceback():find("solution_view", 1, true) then
        error("get_state changed")
      end
      return get_state(p)
    end
  ]])
  child.lua(
    [[
    local root, store = ...
    require("utils.solution_view").store_file = store
    vim.cmd.cd(root)
    vim.cmd.edit(root .. "/A/main.cpp")
    Snacks.explorer()
    local function ex() return Snacks.picker.get({ source = "explorer" })[1] end
    vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)
  ]],
    { dir, dir .. "/state/solution-view.json" }
  )
  local rows = child.lua_get([[(function()
    local out = {}
    for item in Snacks.picker.get({ source = "explorer" })[1]:iter() do
      table.insert(out, item.node and "solution row" or vim.fs.basename(item.file))
    end
    return out
  end)()]])
  eq(vim.tbl_contains(rows, "other.txt"), true)
  eq(vim.tbl_contains(rows, "solution row"), false)
  -- Only the solution view's: opening main.cpp also starts clangd, which has its own to say.
  local notes = vim.tbl_filter(function(n)
    return n:match("^Solution view") ~= nil
  end, child.lua_get("notes"))
  eq(#notes, 1)
  eq(notes[1]:match("^Solution view: the solution finder failed") ~= nil, true)
  eq(notes[1]:find("snacks.nvim's CHANGELOG", 1, true) ~= nil, true)
  child.stop()
end

--- Two solutions in `root`, A.sln and B.sln, each with its own project and a file.
---@param root string
local function make_two(root)
  for _, name in ipairs { "A", "B" } do
    vim.fn.mkdir(root .. "/" .. name, "p")
    vim.fn.writefile({
      ('Project("{8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942}") = "%s", "%s\\%s.vcxproj", "{00000000-0000-0000-0000-00000000000%s}"'):format(
        name,
        name,
        name,
        name
      ),
      "EndProject",
    }, root .. "/" .. name .. ".sln")
    vim.fn.writefile(
      { ('<Project><ItemGroup><ClCompile Include="%s.cpp" /></ItemGroup></Project>'):format(name:lower()) },
      root .. "/" .. name .. "/" .. name .. ".vcxproj"
    )
    vim.fn.writefile({ "" }, root .. "/" .. name .. "/" .. name:lower() .. ".cpp")
  end
end

--- In the child: vim.ui.select answers with the item whose name is in _G.answer (nil cancels), and records each
--- question's items as shown.
---@param child MiniTest.child
local function stub_select(child)
  child.lua([[
    _G.questions = {}
    vim.ui.select = function(items, opts, cb)
      local shown = vim.tbl_map(opts.format_item or tostring, items)
      table.insert(questions, shown)
      for _, item in ipairs(items) do
        if _G.answer and vim.fs.basename(item) == _G.answer then
          return cb(item)
        end
      end
      cb(nil)
    end
  ]])
end

T["explorer"]["several solutions: asked once, the choice remembered for the folder; gs chooses again"] = function()
  make_two(dir)
  local child = MiniTest.new_child_neovim()
  H.start(child)
  stub_select(child)
  child.lua('_G.answer = "B.sln"')
  child.lua(
    [[
    local root, store = ...
    require("utils.solution_view").store_file = store
    vim.cmd.cd(root)
    vim.cmd.edit(root .. "/B/b.cpp")
    Snacks.explorer()
  ]],
    { dir, dir .. "/state/solution-view.json" }
  )
  child.lua([[
    _G.ex = function() return Snacks.picker.get({ source = "explorer" })[1] end
    _G.rows = function()
      vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)
      vim.wait(150)
      local out = {}
      for item in ex():iter() do table.insert(out, item.node and item.text or vim.fs.basename(item.file)) end
      return out
    end
  ]])
  -- The question comes once the picker is up; then B's tree, b.cpp revealed.
  child.lua("vim.wait(2000, function() return #questions > 0 end, 20)")
  eq(child.lua_get("questions"), { { "A.sln", "B.sln" } })
  eq(child.lua_get("rows()"), { "B.sln", "B", "Header Files", "Resource Files", "Source Files", "b.cpp" })

  -- Closed and opened again: B without asking.
  child.lua("ex():close(); Snacks.explorer()")
  eq(child.lua_get("rows()")[1], "B.sln")
  eq(#child.lua_get("questions"), 1)

  -- gs: the shown one marked; A chosen.
  child.lua('_G.answer = "A.sln"; ex():action("solution_choose")')
  eq(child.lua_get("questions")[2], { "A.sln", "B.sln  (shown now)" })
  eq(child.lua_get("rows()")[1], "A.sln")
  child.stop()
end

T["explorer"]["several solutions: the real question (Snacks' select) is still open once the explorer is up"] = function()
  make_two(dir)
  local child = MiniTest.new_child_neovim()
  H.start(child)
  child.lua(
    [[
    local root, store = ...
    require("utils.solution_view").store_file = store
    vim.cmd.cd(root)
    vim.cmd.edit(root .. "/A/a.cpp")
    Snacks.explorer()
  ]],
    { dir, dir .. "/state/solution-view.json" }
  )
  -- Brent's case: the explorer took the focus as it finished opening, and the question closed as if cancelled.
  child.lua("vim.wait(1500, function() return false end, 50)")
  local open = child.lua_get([[(function()
    local select = Snacks.picker.get({ source = "select" })[1]
    if not select then return "no question open" end
    local items = {}
    for item in select:iter() do table.insert(items, item.text) end
    return { items = items, focused = select:is_focused() }
  end)()]])
  -- Snacks' select numbers its items.
  eq(open, { items = { "1 A.sln", "2 B.sln" }, focused = true })
  child.stop()
end

T["explorer"]["several solutions, the question cancelled: the file view, and S asks again"] = function()
  make_two(dir)
  local child = MiniTest.new_child_neovim()
  H.start(child)
  stub_select(child)
  child.lua(
    [[
    local root, store = ...
    require("utils.solution_view").store_file = store
    vim.cmd.cd(root)
    vim.cmd.edit(root .. "/A/a.cpp")
    Snacks.explorer()
    _G.ex = function() return Snacks.picker.get({ source = "explorer" })[1] end
    vim.wait(2000, function() return #questions > 0 end, 20)
    vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)
  ]],
    { dir, dir .. "/state/solution-view.json" }
  )
  eq(child.lua_get("#questions"), 1)
  eq(
    child.lua_get("(function() for item in ex():iter() do if item.node then return true end end return false end)()"),
    false
  )
  child.lua('_G.answer = "A.sln"; ex():action("solution_toggle_mode")')
  eq(child.lua_get("#questions"), 2)
  child.lua("vim.wait(3000, function() local p = ex(); return not p:is_active() end, 20); vim.wait(150)")
  eq(child.lua_get("(function() for item in ex():iter() do return item.text end end)()"), "A.sln")
  child.stop()
end

T["explorer"]["a changed file with an error shows both marks, as in the file view"] = function()
  make_solution(dir)
  for _, args in ipairs { { "init", "-q" }, { "add", "." }, { "commit", "-q", "-m", "init" } } do
    local r =
      vim.system(vim.list_extend({ "git", "-c", "user.name=t", "-c", "user.email=t@t" }, args), { cwd = dir }):wait()
    assert(r.code == 0, r.stderr)
  end
  vim.fn.writefile({ "int main() { return 1; }" }, dir .. "/A/main.cpp")
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  child.lua_get("rows()")
  -- On main.cpp's buffer: with the explorer focused, buffer 0 is its list.
  child.lua(
    [[
    local ns = vim.api.nvim_create_namespace("test")
    local buf = vim.fn.bufnr(...)
    vim.diagnostic.set(ns, buf, { { lnum = 0, col = 0, message = "bad", severity = vim.diagnostic.severity.ERROR } })
  ]],
    { dir .. "/A/main.cpp" }
  )
  -- The git read and the diagnostics refresh both come in the background.
  local marks = child.lua([[
    local got
    vim.wait(5000, function()
      for item in ex():iter() do
        if item.text == "main.cpp" and item.status and item.severity then
          got = { item.status, item.severity }
        end
      end
      return got ~= nil
    end, 50)
    return got
  ]])
  child.stop()
  eq(marks, { " M", 1 })
end

T["explorer"]["search: matches keep their parents; <CR> ends the search on the row, in the tree"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  child.lua_get("rows()")
  -- Header Files is closed, util.h unseen: a search finds it all the same.
  -- As typing it would: input:set fills the input; typing's TextChanged is what runs the find.
  child.lua('ex().input:set("util", ""); ex():find()')
  child.lua("vim.wait(1000, function() return ex():count() > 0 and ex():count() < 6 end, 20)")
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "util.h" })
  child.lua([[
    for item, idx in ex():iter() do if item.text == "util.h" then ex().list:view(idx) end end
    ex():action("confirm")
  ]])
  child.lua("vim.wait(1000, function() return ex():filter():is_empty() end, 20)")
  eq(child.lua_get("rows()"), { "S.sln", "A", "Header Files", "util.h", "Resource Files", "Source Files", "main.cpp" })
  eq(child.lua_get("current()"), "util.h")
  child.stop()
end

T["explorer"]["a project file saved in Neovim: the tree reads it again"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  child.lua_get("rows()")
  -- In the main window: A.vcxproj gets a new source file, saved with :write.
  vim.fn.writefile({ "" }, dir .. "/A/extra.cpp")
  child.lua(
    [[
    vim.cmd.wincmd("p")
    vim.cmd.edit(...)
    vim.api.nvim_buf_set_lines(0, 1, 1, false, { '<ClCompile Include="extra.cpp" />' })
    vim.cmd.write()
  ]],
    { dir .. "/A/A.vcxproj" }
  )
  local found = child.lua([[
    return vim.wait(3000, function()
      for item in ex():iter() do if item.text == "extra.cpp" then return true end end
    end, 50)
  ]])
  child.stop()
  eq(found, true)
end

T["explorer"]["following: another file in the main window is revealed, the cursor on it"] = function()
  make_solution(dir)
  local child = MiniTest.new_child_neovim()
  open_explorer(child, dir, dir .. "/A/main.cpp")
  child.lua_get("rows()")
  child.lua(
    [[
    vim.cmd.wincmd("p")
    vim.cmd.edit(...)
  ]],
    { dir .. "/A/util.h" }
  )
  local now = child.lua([[
    vim.wait(3000, function()
      local item = ex():current()
      return item and item.text == "util.h"
    end, 50)
    return (ex():current() or {}).text
  ]])
  eq(now, "util.h")
  eq(vim.tbl_contains(child.lua_get("rows()"), "util.h"), true)
  child.stop()
end

T["explorer"]["Snacks internals the solution view uses"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  -- Each one is listed in lua/utils/solution_view.lua's notes. A failure here after a Snacks update names what moved.
  local types = child.lua([[
    local explorer = require("snacks.picker.source.explorer")
    local actions = require("snacks.explorer.actions")
    local out = {
      ["source.explorer.explorer"] = type(explorer.explorer),
      ["source.explorer.get_state"] = type(explorer.get_state),
      ["source.explorer.setup"] = type(explorer.setup),
      ["explorer.actions.update"] = type(actions.update),
      ["explorer.actions.reveal"] = type(actions.reveal),
      ["picker.format.file"] = type(Snacks.picker.format.file),
      ["picker.format.tree"] = type(Snacks.picker.format.tree),
      ["picker.actions.jump"] = type(Snacks.picker.actions.jump),
      ["util.icon"] = type(Snacks.util.icon),
      ["picker.util.align"] = type(Snacks.picker.util.align),
    }
    for _, name in ipairs({ "confirm", "explorer_close", "explorer_close_all", "explorer_update", "explorer_open",
        "explorer_yank", "explorer_add", "explorer_del", "explorer_rename", "explorer_copy", "explorer_move",
        "explorer_paste", "explorer_up", "explorer_focus", "explorer_git_next", "explorer_git_prev",
        "explorer_diagnostic" }) do
      out["explorer.actions." .. name] = type(actions.actions[name])
    end
    local picker = require("snacks.picker.core.picker")
    for _, m in ipairs({ "cwd", "current", "iter", "find", "action", "count" }) do
      out["picker:" .. m] = type(picker[m])
    end
    return out
  ]])
  child.stop()
  for name, t in pairs(types) do
    eq({ name, t }, { name, "function" })
  end
end

return T
