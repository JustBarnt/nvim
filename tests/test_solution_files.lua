-- The solution-aware files picker (lua/utils/solution_files.lua): the rows as data first, then <leader>ff, the switch
-- between views and the link with the explorer, in a child Neovim with the whole config.
local files = require("utils.solution_files")
local view = require("utils.solution_view")
local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality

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

local CPP = "8BC9CEB8-8B4A-11D0-8D11-00A0C91BC942"
local FOLDER = "2150E333-8FDC-42A3-9474-1A3956D46DE8"

--- In `root\S`: S.sln with a solution item (README.md) and projects A and B. Both list ..\shared\common.h; A has
--- main.cpp and a file behind an undefined macro; B has b.cpp and a header outside the solution's folder.
---@param root string
---@return string sln
local function make_solution(root)
  local s = root .. "/S"
  for _, d in ipairs { "/S/A", "/S/B", "/S/shared" } do
    vim.fn.mkdir(root .. d, "p")
  end
  vim.fn.writefile({
    ('Project("{%s}") = "Solution Items", "Solution Items", "{00000000-0000-0000-0000-0000000000F1}"'):format(FOLDER),
    "\tProjectSection(SolutionItems) = preProject",
    "\t\tREADME.md = README.md",
    "\tEndProjectSection",
    "EndProject",
    ('Project("{%s}") = "A", "A\\A.vcxproj", "{00000000-0000-0000-0000-00000000000A}"'):format(CPP),
    "EndProject",
    ('Project("{%s}") = "B", "B\\B.vcxproj", "{00000000-0000-0000-0000-00000000000B}"'):format(CPP),
    "EndProject",
  }, s .. "/S.sln")
  vim.fn.writefile({
    "<Project><ItemGroup>",
    '<ClCompile Include="main.cpp" /><ClInclude Include="..\\shared\\common.h" />',
    '<ClCompile Include="$(Generated)gen.cpp" />',
    "</ItemGroup></Project>",
  }, s .. "/A/A.vcxproj")
  vim.fn.writefile({
    "<Project><ItemGroup>",
    '<ClCompile Include="b.cpp" /><ClInclude Include="..\\shared\\common.h" />',
    '<ClInclude Include="..\\..\\outside.h" />',
    "</ItemGroup></Project>",
  }, s .. "/B/B.vcxproj")
  for _, f in ipairs { "/S/README.md", "/S/A/main.cpp", "/S/B/b.cpp", "/S/shared/common.h", "/outside.h" } do
    vim.fn.writefile({ "" }, root .. f)
  end
  vim.fn.writefile({ "" }, s .. "/not-in-any-project.txt")
  return s .. "/S.sln"
end

--- The state with every project read, as after load_all.
---@param sln string
---@return utils.solution_view.State
local function loaded(sln)
  local state = assert(view.state(sln))
  for node in require("utils.solution").walk(state.root) do
    if node.kind == "project" then
      state.loaded[node.id] = true
    end
  end
  return state
end

T["items"] = MiniTest.new_set()

T["items"]["every file once, relative to the solution, solution items in, unresolved paths out"] = function()
  local items = files.items(loaded(make_solution(dir)))
  -- By path in lower case; a file above the solution's folder gets "../", as wxWidgets\build\msw's sources do.
  eq(
    vim.tbl_map(function(i)
      return i.text
    end, items),
    {
      "../outside.h B",
      "A/main.cpp A",
      "B/b.cpp B",
      "README.md",
      "shared/common.h A, B",
    }
  )
  eq(items[1].file, dir .. "/outside.h")
  eq(items[2].file, dir .. "/S/A/main.cpp")
  eq(items[4].project, nil)
end

T["items"]["a file in two projects is one row naming both"] = function()
  local items = files.items(loaded(make_solution(dir)))
  local common = vim.tbl_filter(function(i)
    return i.file:find("common.h", 1, true) ~= nil
  end, items)
  eq(#common, 1)
  eq(common[1].project, "A, B")
end

T["items"]["show_project false: text is the path alone"] = function()
  local items = files.items(loaded(make_solution(dir)), false)
  eq(items[5].text, "shared/common.h")
  eq(items[5].project, "A, B")
end

T["items"]["projects not read yet add nothing; the solution items are there at once"] = function()
  local state = assert(view.state(make_solution(dir)))
  eq(
    vim.tbl_map(function(i)
      return i.text
    end, files.items(state)),
    { "README.md" }
  )
end

-- In a child Neovim with the whole config ----------------------------------------------------------------------------

--- Starts the child in `cwd`, the mode store in the temp folder, with helpers: fp() is the open files picker of either
--- view, rows() its rows' text once its finder is done, title() its title.
---@param child MiniTest.child
---@param cwd string
local function start(child, cwd)
  H.start(child)
  child.lua(
    [[
    local cwd, store = ...
    require("utils.solution_view").store_file = store
    vim.cmd.cd(cwd)
    _G.fp = function()
      return Snacks.picker.get({ source = "solution_files" })[1] or Snacks.picker.get({ source = "files" })[1]
    end
    _G.wait_picker = function(source)
      vim.wait(3000, function()
        local p = Snacks.picker.get({ source = source })[1]
        return p and not p:is_active() and p:count() > 0
      end, 20)
      vim.wait(100)
    end
    _G.rows = function(source)
      wait_picker(source)
      local out = {}
      for item in Snacks.picker.get({ source = source })[1]:iter() do table.insert(out, item.text) end
      return out
    end
    _G.title = function() return fp().title end
    _G.ex = function() return Snacks.picker.get({ source = "explorer" })[1] end
  ]],
    { cwd, dir .. "/state/solution-view.json" }
  )
end

--- Presses <leader>ff, as typed.
---@param child MiniTest.child
local function leader_ff(child)
  child.lua('vim.fn.maparg("<leader>ff", "n", false, true).callback()')
end

T["files"] = MiniTest.new_set()

T["files"]["no solution: Snacks' files picker in the folder, its own title"] = function()
  vim.fn.writefile({ "" }, dir .. "/plain.txt")
  local child = MiniTest.new_child_neovim()
  start(child, dir)
  leader_ff(child)
  eq(child.lua_get('rows("files")'), { "plain.txt" })
  eq(child.lua_get("title()"), "Files")
  child.stop()
end

T["files"]["one solution, nothing stored: the solution view, every project read"] = function()
  local sln = make_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  leader_ff(child)
  child.lua('vim.wait(3000, function() return fp() and fp():count() == 5 end, 20); wait_picker("solution_files")')
  eq(child.lua_get('rows("solution_files")'), {
    "../outside.h B",
    "A/main.cpp A",
    "B/b.cpp B",
    "README.md",
    "shared/common.h A, B",
  })
  eq(child.lua_get("title()"), "Files (solution: S.sln)")
  child.stop()
end

T["files"]["stored file mode: the folder view, titled with the folder"] = function()
  local sln = make_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  child.lua('require("utils.solution_view").remember_mode(..., "file")', { sln })
  leader_ff(child)
  local rows = child.lua_get('rows("files")')
  eq(vim.tbl_contains(rows, "not-in-any-project.txt"), true)
  eq(child.lua_get("title()"), "Files (folder: …\\" .. vim.fs.basename(dir) .. "\\S)")
  child.stop()
end

T["files"]["a row: the file's icon and path, then the projects dimmed; show_project false: the path alone"] = function()
  local sln = make_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  leader_ff(child)
  child.lua('vim.wait(3000, function() return fp() and fp():count() == 5 end, 20); wait_picker("solution_files")')
  local function last_segment()
    return child.lua([[
      for item in fp():iter() do
        if item.file:find("common.h", 1, true) then
          local segs = require("utils.solution_files").format(item, fp())
          return { segs[#segs][1], segs[#segs][2] or "", item.text }
        end
      end
    ]])
  end
  eq(last_segment(), { "  A, B", "SnacksPickerComment", "shared/common.h A, B" })
  child.lua("fp():close()")
  child.lua(
    [[
    local sln = ...
    Snacks.picker.pick("solution_files", { solution = sln, cwd = vim.fs.dirname(sln), show_project = false })
  ]],
    { sln }
  )
  child.lua('vim.wait(3000, function() return fp() and fp():count() == 5 end, 20); wait_picker("solution_files")')
  local seg = last_segment()
  eq(seg[3], "shared/common.h")
  eq(seg[1] ~= "  A, B", true)
  child.stop()
end

T["switch"] = MiniTest.new_set()

T["switch"]["<A-s> in the input and S in the list: the other view, the typed text kept, the mode stored"] = function()
  local sln = make_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  leader_ff(child)
  child.lua('vim.wait(3000, function() return fp() and fp():count() == 5 end, 20); wait_picker("solution_files")')
  child.type_keys("main")
  child.lua("vim.wait(1000, function() return fp():filter().pattern == 'main' end, 20)")
  child.type_keys("<A-s>")
  child.lua('vim.wait(3000, function() return Snacks.picker.get({ source = "files" })[1] ~= nil end, 20)')
  child.lua('wait_picker("files")')
  eq(child.lua_get('Snacks.picker.get({ source = "solution_files" })[1] == nil'), true)
  eq(child.lua_get("fp().opts.source"), "files")
  eq(child.lua_get("fp():filter().pattern"), "main")
  eq(child.lua_get('require("utils.solution_view").remembered_mode(...)', { sln }), "file")

  -- S in the list: back to the solution view, still on "main".
  child.lua("fp().list.win:focus()")
  child.type_keys("S")
  child.lua('vim.wait(3000, function() return Snacks.picker.get({ source = "solution_files" })[1] ~= nil end, 20)')
  child.lua('wait_picker("solution_files")')
  eq(child.lua_get("fp().opts.source"), "solution_files")
  eq(child.lua_get("fp():filter().pattern"), "main")
  eq(child.lua_get('rows("solution_files")'), { "A/main.cpp A" })
  eq(child.lua_get('require("utils.solution_view").remembered_mode(...)', { sln }), "solution")

  -- Back to the folder view, closed: the next explorer opens in the mode the picker stored.
  child.lua('fp():action("solution_files_toggle")')
  child.lua('vim.wait(3000, function() return Snacks.picker.get({ source = "files" })[1] ~= nil end, 20)')
  child.lua("fp():close(); Snacks.explorer()")
  child.lua("vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)")
  eq(child.lua_get('require("utils.solution_view").picker_state(ex()).mode'), "file")
  child.stop()
end

T["switch"]["no solution: a note, and the picker stays"] = function()
  vim.fn.writefile({ "" }, dir .. "/plain.txt")
  local child = MiniTest.new_child_neovim()
  start(child, dir)
  child.lua("_G.notes = {}; vim.notify = function(m) table.insert(notes, m) end")
  leader_ff(child)
  child.lua('wait_picker("files")')
  child.type_keys("<A-s>")
  child.lua("vim.wait(200)")
  eq(child.lua_get("notes")[1]:match("^Solution view: no %.sln, %.slnx or %.vcxproj at or above") ~= nil, true)
  eq(child.lua_get("fp().opts.source"), "files")
  child.stop()
end

-- Also the case of a picker that opens with no rows (no solution items, no project read yet): without show_empty,
-- Snacks closed it at once with "No results".
T["switch"]["several solutions: the folder view; the switch asks which, then shows it"] = function()
  for _, name in ipairs { "A", "B" } do
    vim.fn.writefile({
      ('Project("{%s}") = "%s", "%s\\%s.vcxproj", "{00000000-0000-0000-0000-00000000000%s}"'):format(
        CPP,
        name,
        name,
        name,
        name
      ),
      "EndProject",
    }, dir .. "/" .. name .. ".sln")
    vim.fn.mkdir(dir .. "/" .. name, "p")
    vim.fn.writefile(
      { ('<Project><ItemGroup><ClCompile Include="%s.cpp" /></ItemGroup></Project>'):format(name:lower()) },
      dir .. "/" .. name .. "/" .. name .. ".vcxproj"
    )
    vim.fn.writefile({ "" }, dir .. "/" .. name .. "/" .. name:lower() .. ".cpp")
  end
  local child = MiniTest.new_child_neovim()
  start(child, dir)
  child.lua([[
    _G.questions = {}
    vim.ui.select = function(items, opts, cb)
      table.insert(questions, vim.tbl_map(opts.format_item, items))
      for _, item in ipairs(items) do
        if vim.fs.basename(item) == "B.sln" then return cb(item) end
      end
    end
  ]])
  leader_ff(child)
  child.lua('wait_picker("files")')
  eq(child.lua_get("fp().opts.source"), "files")
  child.type_keys("<A-s>")
  child.lua('vim.wait(3000, function() return Snacks.picker.get({ source = "solution_files" })[1] ~= nil end, 20)')
  eq(child.lua_get("questions"), { { "A.sln", "B.sln" } })
  eq(child.lua_get('rows("solution_files")'), { "B/b.cpp B" })
  eq(child.lua_get("title()"), "Files (solution: B.sln)")
  -- Remembered for the folder, as the explorer's gs does: <leader>ff goes straight to B now.
  child.lua("fp():close()")
  leader_ff(child)
  eq(child.lua_get('rows("solution_files")'), { "B/b.cpp B" })
  eq(#child.lua_get("questions"), 1)
  child.stop()
end

T["explorer"] = MiniTest.new_set()

T["explorer"]["S in the explorer, then <leader>ff: the explorer's mode"] = function()
  local sln = make_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  child.lua("Snacks.explorer()")
  child.lua("vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)")
  child.lua('ex():action("solution_toggle_mode")')
  child.lua("vim.wait(500)")
  eq(child.lua_get('require("utils.solution_view").remembered_mode(...)', { sln }), "file")
  leader_ff(child)
  child.lua('wait_picker("files")')
  eq(child.lua_get("fp().opts.source"), "files")
  child.stop()
end

T["explorer"]["an open explorer switches mode with the picker"] = function()
  local sln = make_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  child.lua("Snacks.explorer()")
  child.lua("vim.wait(3000, function() local p = ex(); return p and p:count() > 0 and not p:is_active() end, 20)")
  local function explorer_mode()
    child.lua("vim.wait(3000, function() return not ex():is_active() end, 20); vim.wait(100)")
    return child.lua_get([[{
      require("utils.solution_view").picker_state(ex()).mode,
      (function() for item in ex():iter() do return item.node ~= nil end end)(),
    }]])
  end
  eq(explorer_mode(), { "solution", true })
  leader_ff(child)
  child.lua('wait_picker("solution_files")')
  child.lua('fp():action("solution_files_toggle")')
  child.lua('vim.wait(3000, function() return Snacks.picker.get({ source = "files" })[1] ~= nil end, 20)')
  -- File mode, and its rows are Snacks' own (no solution node).
  eq(explorer_mode(), { "file", false })
  child.lua('fp():action("solution_files_toggle")')
  child.lua('vim.wait(3000, function() return Snacks.picker.get({ source = "solution_files" })[1] ~= nil end, 20)')
  eq(explorer_mode(), { "solution", true })
  child.stop()
end

T["grep"] = MiniTest.new_set()

T["grep"]["search_dirs: one folder each, any case; over the limit the folder holding them all, with a note"] = function()
  local state = loaded(make_solution(dir))
  local search = files.search_dirs(state)
  eq(search.recursive, false)
  eq(search.note, nil)
  eq(
    vim.tbl_map(function(d)
      return d:lower()
    end, search.dirs),
    -- In the rows' order: ../outside.h, A/, B/, README.md, shared/.
    vim.tbl_map(string.lower, { dir, dir .. "/S/A", dir .. "/S/B", dir .. "/S", dir .. "/S/shared" })
  )
  eq(search.listed[(dir .. "/S/shared/common.h"):lower()], true)
  eq(search.listed[(dir .. "/S/not-in-any-project.txt"):lower()], nil)

  local saved = files.max_args
  files.max_args = 10
  local whole = files.search_dirs(state)
  files.max_args = saved
  eq(whole.dirs, { dir })
  eq(whole.recursive, true)
  eq(
    whole.note,
    ("Whole tree: …\\%s\\%s, too many folders to list"):format(
      vim.fs.basename(vim.fs.dirname(dir)),
      vim.fs.basename(dir)
    )
  )
end

T["grep"]["search_dirs: folders on several drives have no common folder; the ones that fit, with a note"] = function()
  local saved_items, saved_max = files.items, files.max_args
  files.items = function()
    return { { file = "C:/a/one.cpp" }, { file = "D:/b/two.cpp" }, { file = "E:/c/three.cpp" } }
  end
  files.max_args = 14
  local ok, search = pcall(files.search_dirs, {})
  files.items, files.max_args = saved_items, saved_max
  assert(ok, search)
  eq(search.dirs, { "C:/a", "D:/b" })
  eq(search.recursive, false)
  eq(search.note, "Searching 2 of 3 folders")
end

--- The solution of make_solution with "needle" in every file, the one no project lists included, and a git
--- repository that ignores shared/ (so common.h, which the projects list, is git-ignored).
---@param root string
---@return string sln
local function make_grep_solution(root)
  local sln = make_solution(root)
  for _, f in ipairs { "/S/README.md", "/S/A/main.cpp", "/S/B/b.cpp", "/S/shared/common.h", "/outside.h" } do
    vim.fn.writefile({ "int needle = 1;" }, root .. f)
  end
  vim.fn.writefile({ "needle, but in no project" }, root .. "/S/not-in-any-project.txt")
  vim.fn.writefile({ "needles, not the word" }, root .. "/S/B/b.cpp")
  vim.fn.writefile({ "shared/" }, root .. "/.gitignore")
  local r = vim.system({ "git", "init", "-q" }, { cwd = root }):wait()
  assert(r.code == 0, r.stderr)
  return sln
end

--- In the child: gp() is the open grep picker of either view (tab = false: Snacks lists a live picker only once its
--- window shows), grep_files() the file names of its matches once the search is done.
---@param child MiniTest.child
local function grep_helpers(child)
  child.lua([[
    _G.gp = function()
      for _, source in ipairs({ "solution_grep", "grep", "grep_word" }) do
        local p = Snacks.picker.get({ source = source, tab = false })[1]
        if p then return p end
      end
    end
    _G.grep_settle = function()
      vim.wait(5000, function() return gp() ~= nil end, 20)
      vim.wait(5000, function()
        local p = gp()
        return p and not p.title:find("Loading") and not p:is_active()
      end, 20)
      vim.wait(200)
    end
    _G.grep_files = function()
      grep_settle()
      local out = {}
      for item in gp():iter() do table.insert(out, vim.fs.basename(item.file)) end
      table.sort(out)
      return out
    end
  ]])
end

T["grep"]["g/ with a solution: listed files only, outside its folder and git-ignored ones included"] = function()
  local sln = make_grep_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  grep_helpers(child)
  child.lua('require("utils.solution_files").open("grep", { search = "needle" })')
  -- b.cpp holds "needles": grep is not whole-word. not-in-any-project.txt is beside the sources but in no project.
  eq(child.lua_get("grep_files()"), { "README.md", "b.cpp", "common.h", "main.cpp", "outside.h" })
  eq(child.lua_get("gp().title"), "Grep (solution: S.sln)")
  child.stop()
end

T["grep"]["g/ with no solution: Snacks' grep, its own title"] = function()
  vim.fn.writefile({ "needle" }, dir .. "/plain.txt")
  local child = MiniTest.new_child_neovim()
  start(child, dir)
  grep_helpers(child)
  child.lua('vim.fn.maparg("g/", "n", false, true).callback()')
  child.lua('vim.wait(3000, function() return gp() ~= nil end, 20); gp().input:set("", "needle"); gp():find()')
  eq(child.lua_get("grep_files()"), { "plain.txt" })
  eq(child.lua_get("gp().opts.source"), "grep")
  eq(child.lua_get("gp().title"), "Grep")
  child.stop()
end

T["grep"]["waits for the projects: rg runs once, after every project is read"] = function()
  local sln = make_grep_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  grep_helpers(child)
  child.lua([[
    _G.runs = {}
    local grep = require("snacks.picker.source.grep")
    local real = grep.grep
    grep.grep = function(opts, ctx)
      local state = require("utils.solution_view").state(opts.solution)
      local unread = 0
      for node in require("utils.solution").walk(state.root) do
        if node.kind == "project" and not state.loaded[node.id] then unread = unread + 1 end
      end
      table.insert(runs, unread)
      return real(opts, ctx)
    end
    require("utils.solution_files").open("grep", { search = "needle" })
  ]])
  child.lua_get("grep_files()")
  eq(child.lua_get("runs"), { 0 })
  child.stop()
end

T["grep"]["the switch keeps the search both ways; the mode is stored and <leader>ff follows"] = function()
  local sln = make_grep_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  grep_helpers(child)
  child.lua('require("utils.solution_files").open("grep", { search = "needle" })')
  child.lua_get("grep_files()")
  child.lua('gp():action("solution_files_toggle")')
  child.lua('vim.wait(3000, function() local p = gp(); return p and p.opts.source == "grep" end, 20)')
  -- The folder view searches S\ alone: the files directly there and below, listed or not.
  eq(child.lua_get("grep_files()"), { "README.md", "b.cpp", "main.cpp", "not-in-any-project.txt" })
  eq(child.lua_get("gp():filter().search"), "needle")
  eq(child.lua_get('require("utils.solution_view").remembered_mode(...)', { sln }), "file")
  child.lua('gp():action("solution_files_toggle")')
  child.lua('vim.wait(3000, function() local p = gp(); return p and p.opts.source == "solution_grep" end, 20)')
  eq(child.lua_get("gp():filter().search"), "needle")
  eq(child.lua_get('require("utils.solution_view").remembered_mode(...)', { sln }), "solution")
  child.lua("gp():close()")
  leader_ff(child)
  child.lua('wait_picker("solution_files")')
  eq(child.lua_get("fp().opts.source"), "solution_files")
  child.stop()
end

T["grep"]["<leader>sw: the word under the cursor, whole word and fixed; the switch keeps it"] = function()
  local sln = make_grep_solution(dir)
  vim.fn.writefile({ "ne.dle here", "nexdle not" }, dir .. "/S/A/main.cpp")
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  grep_helpers(child)
  -- The cursor on "needle" in common.h.
  child.lua("vim.cmd.edit(...); vim.api.nvim_win_set_cursor(0, { 1, 6 })", { dir .. "/S/shared/common.h" })
  child.lua('vim.fn.maparg("<leader>sw", "n", false, true).callback()')
  -- b.cpp's "needles" is another word.
  eq(child.lua_get("grep_files()"), { "README.md", "common.h", "outside.h" })
  eq(child.lua_get("gp().title"), "Grep word (solution: S.sln)")
  child.lua('gp():action("solution_files_toggle")')
  child.lua('vim.wait(3000, function() local p = gp(); return p and p.opts.source == "grep_word" end, 20)')
  eq(child.lua_get("gp():filter().search"), "needle")
  -- The folder (S\): git ignores shared\, and the file in no project counts here.
  eq(child.lua_get("grep_files()"), { "README.md", "not-in-any-project.txt" })
  child.lua("gp():close()")

  -- Fixed text: "ne.dle" matches main.cpp's dot, not "nexdle".
  child.lua('require("utils.solution_files").open("grep_word", { search = "ne.dle" })')
  child.lua('vim.wait(3000, function() local p = gp(); return p and p.opts.source == "solution_grep" end, 20)')
  eq(child.lua_get("grep_files()"), { "main.cpp" })
  eq(child.lua_get("gp():count()"), 1)
  child.stop()
end

T["grep"]["too many folders: the whole tree, still listed files only, and the title says so"] = function()
  local sln = make_grep_solution(dir)
  local child = MiniTest.new_child_neovim()
  start(child, vim.fs.dirname(sln))
  grep_helpers(child)
  child.lua('require("utils.solution_files").max_args = 10')
  child.lua('require("utils.solution_files").open("grep", { search = "needle" })')
  eq(child.lua_get("grep_files()"), { "README.md", "b.cpp", "common.h", "main.cpp", "outside.h" })
  eq(
    child.lua_get("gp().title"),
    ("Grep (solution: S.sln)  Whole tree: …\\%s\\%s, too many folders to list"):format(
      vim.fs.basename(vim.fs.dirname(dir)),
      vim.fs.basename(dir)
    )
  )
  child.stop()
end

T["Snacks internals the files picker uses"] = function()
  local child = MiniTest.new_child_neovim()
  start(child, dir)
  vim.fn.writefile({ "" }, dir .. "/plain.txt")
  leader_ff(child)
  -- Listed at the top of lua/utils/solution_files.lua. A failure here after a Snacks update names what moved.
  local types = child.lua([[
    wait_picker("files")
    local p = fp()
    return {
      ["picker.title"] = type(p.title),
      ["picker:update_titles"] = type(p.update_titles),
      ["picker.list:set_target"] = type(p.list.set_target),
      ["picker:filter().pattern"] = type(p:filter().pattern),
      ["picker.format.file"] = type(Snacks.picker.format.file),
      ["source.grep.grep"] = type(require("snacks.picker.source.grep").grep),
    }
  ]])
  child.stop()
  eq(types, {
    ["picker.title"] = "string",
    ["picker:update_titles"] = "function",
    ["picker.list:set_target"] = "function",
    ["picker:filter().pattern"] = "string",
    ["picker.format.file"] = "function",
    ["source.grep.grep"] = "function",
  })
end

T["Utils.solution_files resolves, and lua/utils/init.lua lists it"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  eq(child.lua_get("type(Utils.solution_files.files)"), "function")
  child.stop()
  local init = table.concat(vim.fn.readfile(H.root .. "/lua/utils/init.lua"), "\n")
  eq(init:find("---@field solution_files utils.solution_files", 1, true) ~= nil, true)
end

return T
