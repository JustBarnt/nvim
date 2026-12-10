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

---@return string description of the global K mapping, "" when there is none
local function k_map()
  return child.lua_get([[vim.fn.maparg("K", "n", false, true).desc or ""]])
end

T["K is not mapped after startup"] = function()
  eq(k_map(), "")
end

T["Visual Studio's debugger keys are mapped"] = function()
  local keys = { "<F5>", "<S-F5>", "<C-S-F5>", "<F9>", "<F10>", "<C-F10>", "<F11>", "<S-F11>", "<C-S-F11>" }
  local descs = child.lua_get(
    [[vim.tbl_map(function(lhs) return vim.fn.maparg(lhs, "n", false, true).desc or "" end, ...)]],
    { keys }
  )
  eq(descs, {
    "Continue / Start",
    "Terminate",
    "Restart",
    "Toggle Breakpoint",
    "Step Over",
    "Run to Cursor",
    "Step Into",
    "Step Out",
    "Restart Frame",
  })
  -- The arrows move the cursor again, stopped or not.
  eq(child.lua_get([[vim.fn.maparg("<Down>", "n")]]), "")
  eq(child.lua_get([[vim.fn.maparg("<leader>dq", "x", false, true).desc]]), "Quick Watch")
end

-- easy-dotnet registers its adapter at startup, which loads nvim-dap with it (5e-3, option A).
T["easy-dotnet registers its adapter and C# config with nvim-dap"] = function()
  local result = child.lua([[
    require("lazy").load { plugins = { "easy-dotnet.nvim" } }
    local dap = require("dap")
    return {
      adapter = type(dap.adapters["easy-dotnet"]),
      cs = vim.tbl_map(function(c) return c.name end, dap.configurations.cs or {}),
      mem_cpu_usage = require("easy-dotnet.options").get_option("debugger").mem_cpu_usage,
    }
  ]])
  eq(result, { adapter = "function", cs = { "easy-dotnet" }, mem_cpu_usage = false })
end

--- Replaces nvim-dap's session list with `sessions` (stand-ins with only the fields any_stopped reads), then runs
--- the update the listeners run.
---@param sessions table
local function with_sessions(sessions)
  child.lua("local s = ...; require('dap').sessions = function() return s end; Utils.dap.update_stopped()", {
    sessions,
  })
end

T["K is the debugger's hover only while a thread is stopped"] = function()
  with_sessions { [1] = { stopped_thread_id = 7 } }
  eq(k_map(), "Debug Hover")
  eq(child.lua_get("Utils.dap.stopped"), true)
  -- PHP's Listen for Xdebug: the request ran on, the session stays open.
  with_sessions { [1] = {} }
  eq(k_map(), "")
  eq(child.lua_get("Utils.dap.stopped"), false)
  with_sessions {}
  eq(k_map(), "")
end

T["a stopped child session or a second session counts"] = function()
  with_sessions { [1] = { children = { [1] = { stopped_thread_id = 1 } } } }
  eq(k_map(), "Debug Hover")
  with_sessions { [1] = {}, [2] = { stopped_thread_id = 2 } }
  eq(k_map(), "Debug Hover")
end

T["the LSP's K hands over to the debugger's hover while stopped"] = function()
  local result = child.lua([[
    local calls = {}
    Utils.dap.hover = function() table.insert(calls, "debug") end
    local k = Utils.dap.hover_or(function() table.insert(calls, "lsp") end)
    k()
    Utils.dap.stopped = true
    k()
    return calls
  ]])
  eq(result, { "lsp", "debug" })
end

T["the listeners that update K are registered"] = function()
  local result = child.lua([[
    local dap = require("dap")
    local ok = {}
    for _, event in ipairs { "event_stopped", "event_continued", "event_terminated", "event_exited", "continue" } do
      ok[event] = dap.listeners.after[event]["user.dap"] == Utils.dap.update_stopped
    end
    return ok
  ]])
  eq(result, {
    event_stopped = true,
    event_continued = true,
    event_terminated = true,
    event_exited = true,
    continue = true,
  })
end

--- Opens a 30-line file with the cursor on line 1, then clicks screen cell `col` (1-based, from the window's left
--- edge) on buffer line 5. Returns the breakpoint lines nvim-dap placed, the cursor line after the click, and the
--- margin's width (the cells left of line 5's number as drawn).
---@param col integer
---@return { breakpoints: integer[], cursor: integer, margin: integer }
local function click_line_5(col)
  local at = child.lua(
    [[
    local file = vim.fn.tempname() .. ".lua"
    -- Line 5 opens a function, so it has a fold for a click to (wrongly) toggle.
    local lines = vim.tbl_map(function(i) return "local a" .. i .. " = " .. i end, vim.fn.range(1, 30))
    lines[5], lines[7] = "local function f()", "end"
    vim.fn.writefile(lines, file)
    vim.cmd.edit(file)
    -- Click functions are recorded when the column is drawn: without a redraw the click finds none, and the test
    -- missed Snacks' fold toggle.
    vim.cmd.redraw()
    local win = vim.api.nvim_get_current_win()
    return { row = vim.fn.screenpos(win, 5, 1).row - 1, col = vim.fn.win_screenpos(win)[2] - 1 + ... - 1 }
  ]],
    { col }
  )
  -- Requests of their own: typed input is only read between requests.
  child.api.nvim_input_mouse("left", "press", "", 0, at.row, at.col)
  child.api.nvim_input_mouse("left", "release", "", 0, at.row, at.col)
  return child.lua([[
    local function lines()
      if not package.loaded.dap then return {} end
      local placed = vim.fn.sign_getplaced(0, { group = "dap_breakpoints" })[1].signs
      return vim.tbl_map(function(s) return s.lnum end, placed)
    end
    vim.wait(300, function() return #lines() > 0 end)
    local drawn = vim.api.nvim_eval_statusline(vim.wo.statuscolumn, { use_statuscol_lnum = 5 }).str
    return {
      breakpoints = lines(),
      cursor = vim.fn.line("."),
      margin = drawn:find("%d") - 1,
      textoff = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1].textoff,
      fold = { level = vim.fn.foldlevel(5), closed = vim.fn.foldclosed(5) ~= -1 },
    }
  ]])
end

-- The cursor goes to the line: Neovim moves it there before it calls the column's click function.
T["a click left of the line number toggles a breakpoint there, without toggling the fold"] = function()
  local result = click_line_5(1)
  eq(result.margin >= 2, true)
  eq({ result.breakpoints, result.cursor, result.fold.closed }, { { 5 }, 5, false })
  eq(result.fold.level > 0, true)
end

T["a click elsewhere in the column only moves the cursor, without toggling the fold"] = function()
  local first = click_line_5(1)
  -- Back to a file without breakpoints, then a click on the number's first digit, then on the column's last cell
  -- (the fold icon's side).
  for _, col in ipairs { first.margin + 1, first.textoff } do
    H.start(child)
    local result = click_line_5(col)
    eq({ result.breakpoints, result.cursor, result.fold.closed }, { {}, 5, false })
    eq(result.fold.level > 0, true)
  end
end

T["<leader>d keeps only what has no F-key, with <leader>du for the view"] = function()
  local replaced = { "<leader>db", "<leader>dc", "<leader>dC", "<leader>di", "<leader>do", "<leader>dO" }
  vim.list_extend(replaced, { "<leader>dr", "<leader>dt" })
  local get = [[vim.tbl_map(function(lhs) return vim.fn.maparg(lhs, "n", false, true).desc or "" end, ...)]]
  eq(child.lua_get(get, { replaced }), { "", "", "", "", "", "", "", "" })
  eq(child.lua_get([[vim.fn.maparg("<leader>du", "n", false, true).desc]]), "Toggle Debug View")
  eq(child.lua_get([[vim.fn.maparg("<leader>dB", "n", false, true).desc]]), "Conditional Breakpoint")
end

T["VSNeo leaves the F-keys' jobs to Visual Studio too"] = function()
  H.start(child, { vsneo = true })
  local replaced = { "<leader>db", "<leader>dc", "<leader>dC", "<leader>di", "<leader>do", "<leader>dO" }
  vim.list_extend(replaced, { "<leader>dr", "<leader>dt" })
  local get = [[vim.tbl_map(function(lhs) return vim.fn.maparg(lhs, "n") end, ...)]]
  eq(child.lua_get(get, { replaced }), { "", "", "", "", "", "", "", "" })
  eq(#H.vsneo_calls_for(child, "n", "<leader>dp") > 0, true)
end

T["<F9> is mapped, and loading nvim-dap registers the listener and signs"] = function()
  eq(child.lua_get([[vim.fn.maparg("<F9>", "n", false, true).desc]]), "Toggle Breakpoint")
  child.lua([[require("dap")]])
  eq(child.lua_get([[require("dap").listeners.on_session["user.dap"] == Utils.dap.on_session]]), true)
  eq(child.lua_get([[vim.fn.sign_getdefined("DapBreakpoint")[1].text == Utils.ui.icons.dap.Breakpoint]]), true)
end

T["loading nvim-dap registers codelldb and both C/C++ configs"] = function()
  local result = child.lua([[
    local dap = require("dap")
    local names = function(ft)
      return vim.tbl_map(function(c) return c.name end, dap.configurations[ft])
    end
    return {
      adapter = dap.adapters.codelldb.executable.command:match("mason/packages/codelldb/extension/adapter/codelldb%.exe$") ~= nil,
      c = names("c"),
      cpp = names("cpp"),
    }
  ]])
  eq(result, { adapter = true, c = { "CMake target", "Executable path" }, cpp = { "CMake target", "Executable path" } })
end

T["loading nvim-dap registers the php adapter and configs"] = function()
  local result = child.lua([[
    local dap = require("dap")
    return {
      command = dap.adapters.php.command,
      script = dap.adapters.php.args[1]:match("mason/packages/php%-debug%-adapter/extension/out/phpDebug%.js$") ~= nil,
      names = vim.tbl_map(function(c) return c.name end, dap.configurations.php),
    }
  ]])
  eq(result, {
    command = "node",
    script = true,
    names = { "Listen for Xdebug", "Run this file" },
  })
end

T["php-debug.ini next to the php on PATH is used for debug runs"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({}, vim.fs.joinpath(dir, "php.exe"))
  local result = child.lua(
    [[
    local dir = ...
    vim.env.PATH = dir .. ";" .. vim.env.PATH
    local without = Utils.dap.php_ini_args()
    vim.fn.writefile({}, vim.fs.joinpath(dir, "php-debug.ini"))
    local with = Utils.dap.php_ini_args()
    local config = vim.iter(require("dap").configurations.php):find(function(c) return c.name == "Run this file" end)
    local run_file = config.runtimeArgs()
    return { without = without, with = with, run_file = run_file[2] }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  local ini = vim.fs.joinpath(dir, "php-debug.ini")
  eq(result, { without = {}, with = { "-c", ini }, run_file = ini })
end

T["CMake targets come from each preset's file api reply, labelled by preset"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({
    vim.json.encode {
      version = 3,
      configurePresets = {
        { name = "ninja-debug", binaryDir = "${sourceDir}/build/${presetName}" },
        { name = "vs", binaryDir = "${sourceDir}/build/${presetName}" },
        -- Never configured: adds nothing.
        { name = "unconfigured", binaryDir = "${sourceDir}/build/${presetName}" },
      },
    },
  }, dir .. "/CMakePresets.json")
  H.cmake_reply(dir .. "/build/ninja-debug", { { name = "Debug", exe = "app.exe" } })
  H.cmake_reply(dir .. "/build/vs", { { name = "Debug", exe = "Debug/app.exe" }, { name = "Release", exe = "x.exe" } })
  local result = child.lua(
    [[
    local targets, root = Utils.dap.cmake_targets(...)
    return { root = root, labels = vim.tbl_map(Utils.dap.target_label, targets), path = targets[2].path }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(
    result,
    { root = dir, labels = { "app (ninja-debug)", "app (vs, Debug)" }, path = dir .. "/build/vs/Debug/app.exe" }
  )
end

T["the CMake target config aborts with a notification when nothing is configured"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(
    { vim.json.encode { version = 3, configurePresets = { { name = "x" } } } },
    dir .. "/CMakePresets.json"
  )
  local result = child.lua(
    [[
    vim.cmd.cd(...)
    local notes = {}
    vim.notify = function(msg) table.insert(notes, msg) end
    -- Stands in for nvim-dap's run coroutine: records what the config's program resumes it with.
    local got
    local run_co = coroutine.create(function() got = coroutine.yield() end)
    coroutine.resume(run_co)
    coroutine.resume(Utils.dap.cmake_program(), run_co)
    vim.wait(1000, function() return got ~= nil end)
    return { aborted = got == require("dap").ABORT, notes = notes }
  ]],
    { dir }
  )
  vim.fn.delete(dir, "rf")
  eq(result.aborted, true)
  eq(#result.notes, 1)
  eq(result.notes[1]:find("<leader>or", 1, true) ~= nil, true)
end

--- Loads nvim-dap-view (its config wraps vim.ui.input), opens a three-line buffer with `filetype` and the cursor on
--- line 2, then asks vim.ui.input with `opts`. The answer lands in _G.answer: { value = input } once confirmed.
---@param filetype string
---@param opts table
local function ask_in(filetype, opts)
  child.lua(
    [[
    local filetype, opts = ...
    require("lazy").load { plugins = { "nvim-dap-view" } }
    vim.bo.filetype = filetype
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two", "three" })
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    _G.parent = vim.api.nvim_get_current_win()
    vim.ui.input(opts, function(input) _G.answer = { value = input } end)
  ]],
    { filetype, opts }
  )
end

---@return { value: string? }?
local function answer()
  return child.lua("vim.wait(1000, function() return _G.answer ~= nil end); return _G.answer")
end

T["a dap-view prompt edits in place over the cursor line"] = function()
  ask_in("dap-view", { prompt = "Expression: ", default = "count" })
  local float = child.lua([[
    local win = vim.api.nvim_get_current_win()
    return {
      relative = vim.api.nvim_win_get_config(win).relative,
      row = vim.fn.win_screenpos(win)[1],
      line_row = vim.fn.screenpos(_G.parent, 2, 1).row,
      text = vim.api.nvim_get_current_line(),
      mode = vim.api.nvim_get_mode().mode,
    }
  ]])
  eq(float.row, float.line_row)
  float.row, float.line_row = nil, nil
  eq(float, { relative = "win", text = "count", mode = "i" })
  child.type_keys("<BS><BS>", "<CR>")
  eq(answer(), { value = "cou" })
  eq(child.lua_get("vim.api.nvim_get_current_win() == _G.parent"), true)
  eq(child.lua_get("vim.api.nvim_get_mode().mode"), "n")
end

T["Esc in normal mode cancels a dap-view prompt"] = function()
  ask_in("dap-view", { prompt = "Expression: " })
  child.type_keys("abc", "<Esc>", "<Esc>")
  eq(answer(), {})
  eq(child.lua_get("vim.api.nvim_get_current_win() == _G.parent"), true)
end

T["prompts outside dap-view go to the input in place before"] = function()
  child.lua([[
    _G.asked = {}
    vim.ui.input = function(opts) table.insert(_G.asked, opts.prompt) end
    Utils.dap.wrap_input()
    vim.ui.input({ prompt = "Name: " }, function() end)
  ]])
  eq(child.lua_get("_G.asked"), { "Name: " })
  eq(child.lua_get("#vim.api.nvim_list_wins()"), 1)
end

T["the inline prompt completes with the input's customlist"] = function()
  child.lua([[
    _G.fake_complete = function(arglead, cmdline, pos) return { arglead .. "|" .. cmdline .. "|" .. pos } end
  ]])
  ask_in("dap-view", { prompt = "Expression: ", default = "foo ba", completion = "customlist,v:lua.fake_complete" })
  -- The second call runs with the word removed, as complete() does.
  local result = child.lua([[
    local start = Utils.dap.input_omnifunc(1, "")
    vim.api.nvim_set_current_line("foo ")
    vim.api.nvim_win_set_cursor(0, { 1, 4 })
    return { omnifunc = vim.bo.omnifunc, start = start, matches = Utils.dap.input_omnifunc(0, "ba") }
  ]])
  eq(result, { omnifunc = "v:lua.Utils.dap.input_omnifunc", start = 4, matches = { "ba|foo ba|6" } })
end

T["VSNeo loads no debugger plugin"] = function()
  H.start(child, { vsneo = true })
  local loaded = H.loaded_plugins(child)
  eq(vim.tbl_contains(loaded, "nvim-dap"), false)
  eq(vim.tbl_contains(loaded, "nvim-dap-view"), false)
  eq(child.lua_get("package.loaded.dap == nil"), true)
end

return T
