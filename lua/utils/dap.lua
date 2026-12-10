-- Debugger setup: signs, the stopped-line highlight, K as the debugger's hover while it is stopped, the breakpoint
-- margin click, and
-- the adapters and launch configs per language (C, C++ and PHP here). C# is easy-dotnet's own
-- (lua/plugins/lsp/easy-dotnet.lua).

---@class utils.dap
local M = {}

-- Whether a thread is stopped, kept by M.update_stopped. K shows the debugger's hover only then.
M.stopped = false

--- nvim-dap-view's hover: the value of the word under the cursor, or of the selection in visual mode.
function M.hover()
  require("dap-view").hover()
end

--- `fallback` wrapped to show the debugger's hover instead while a thread is stopped. For the LSP's K, which is
--- buffer-local and so wins over the global K mapped while stopped.
---@param fallback function
---@return function
function M.hover_or(fallback)
  return function(...)
    if M.stopped then
      return M.hover()
    end
    return fallback(...)
  end
end

--- Sets M.stopped, and maps K to the debugger's hover while it holds (for buffers without an LSP), or removes it.
---@param on boolean
function M.set_stopped(on)
  if on == M.stopped then
    return
  end
  M.stopped = on
  if on then
    vim.keymap.set("n", "K", M.hover, { desc = "Debug Hover" })
  else
    pcall(vim.keymap.del, "n", "K")
  end
end

--- Whether any of the sessions, or their child sessions, has a stopped thread: the only time values can be read.
---@param sessions table<integer, dap.Session>
---@return boolean
function M.any_stopped(sessions)
  for _, session in pairs(sessions) do
    if session.stopped_thread_id ~= nil or M.any_stopped(session.children or {}) then
      return true
    end
  end
  return false
end

--- Updates M.stopped (and K) from the sessions. Keyed to a stopped thread, not to an open session: PHP's "Listen for
--- Xdebug" session stays open between requests, with nothing to read. nvim-dap sets stopped_thread_id on a stop and
--- clears it on continue, a step, or event_continued; the listeners in M.setup call this after each.
function M.update_stopped()
  M.set_stopped(M.any_stopped(require("dap").sessions()))
end

--- nvim-dap's on_session listener, which also fires when the last session ends.
---@param _ dap.Session?
---@param _new dap.Session?
function M.on_session(_, _new)
  M.update_stopped()
end

--- Whether a mouse click landed in the status column left of the line number, Visual Studio's breakpoint margin.
--- Found from the column as drawn for the clicked line, so the number's padding counts and the layout (Snacks'
--- statuscolumn) isn't copied here. Lines without a number (wrapped, virtual) have no margin.
---@param pos vim.fn.getmousepos.ret
---@return boolean
function M.in_margin(pos)
  if pos.winid == 0 or pos.line == 0 or pos.wincol < 1 then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(pos.winid)
  local column = vim.wo[pos.winid].statuscolumn
  if vim.bo[buf].buftype ~= "" or column == "" then
    return false
  end
  local drawn = vim.api.nvim_eval_statusline(column, { winid = pos.winid, use_statuscol_lnum = pos.line }).str
  local digit = drawn:find("%d")
  return digit ~= nil and pos.wincol <= vim.fn.strdisplaywidth(drawn:sub(1, digit - 1))
end

--- Toggles a breakpoint on `line` of `win` without moving its cursor, as a margin click does in Visual Studio.
---@param win integer
---@param line integer
function M.toggle_breakpoint_at(win, line)
  vim.api.nvim_win_call(win, function()
    local cursor = vim.api.nvim_win_get_cursor(0)
    vim.api.nvim_win_set_cursor(0, { line, 0 })
    require("dap").toggle_breakpoint()
    vim.api.nvim_win_set_cursor(0, cursor)
  end)
end

--- Snacks' status column click function, replaced (M.install_column_click). Left of the number toggles a breakpoint
--- on that line; elsewhere in the column the click only moves to the line, where Snacks' also toggled a fold. Other
--- buttons do nothing. Neovim has already moved the cursor to the clicked line when this runs, so a margin click
--- moves it too (Visual Studio's doesn't). Scheduled, so nvim-dap loads outside the click's evaluation.
---@param _minwid integer
---@param _clicks integer
---@param button string "l", "r", "m"
function M.column_click(_minwid, _clicks, button)
  if button ~= "l" then
    return
  end
  local pos = vim.fn.getmousepos()
  if pos.winid == 0 or pos.line == 0 then
    return
  end
  local margin = M.in_margin(pos)
  vim.schedule(function()
    if margin then
      M.toggle_breakpoint_at(pos.winid, pos.line)
    else
      vim.api.nvim_set_current_win(pos.winid)
      vim.api.nvim_win_set_cursor(pos.winid, { pos.line, 0 })
    end
  end)
end

--- Makes a status column click run M.column_click. Snacks' column draws `%@v:lua.require'snacks.statuscolumn'
--- .click_fold@` around itself, and Neovim calls that on the press whatever <LeftMouse> is mapped to, so the
--- function itself is replaced: click_fold is Snacks' module field, not a documented API, so a Snacks update can
--- rename it (then clicks toggle folds again). Snacks has no option for its click.
function M.install_column_click()
  require("snacks.statuscolumn").click_fold = M.column_click
end

--- Opens nvim-dap-view on one of its views. jump_to_view only works while the panel is open, and open() rebuilds
--- the panel, so it opens only when no window in this tab shows it.
---@param view dapview.Section
function M.show(view)
  local dap_view = require("dap-view")
  local open = vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(win)
    return vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "dap-view"
  end)
  if not open then
    dap_view.open()
  end
  dap_view.jump_to_view(view)
end

-- nvim-dap-view's windows: the panel and the hover float.
local view_filetypes = { ["dap-view"] = true, ["dap-view-hover"] = true }

--- Omnifunc for M.inline_input's buffer: hands the input's `customlist` completion what the command line would.
--- Like the command line, the word completed starts after the last blank, and the matches replace that word.
---@param findstart integer
---@param base string
---@return integer|string[]
function M.input_omnifunc(findstart, base)
  local before = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
  if findstart == 1 then
    return #before - #before:match("%S*$")
  end
  local cmdline = before .. base
  -- Evaluated as an expression: call() takes no v:lua name, and dap-view's is one.
  local call = ("%s(%s, %s, %d)"):format(
    vim.b.user_input_complete,
    vim.fn.string(base),
    vim.fn.string(cmdline),
    #cmdline
  )
  return vim.fn.eval(call)
end

--- vim.ui.input in place: a one-line buffer over the cursor line, the prompt shown before the text. Enter confirms,
--- Esc in normal mode, <C-c> or leaving the window cancels. A buffer rather than a prompt, so motions, text objects
--- and undo work as in any buffer, as they did in nvim-dap-ui's watches.
---@param opts { prompt?: string, default?: string, completion?: string }
---@param on_confirm fun(input: string?)
function M.inline_input(opts, on_confirm)
  local parent = vim.api.nvim_get_current_win()
  local info = vim.fn.getwininfo(parent)[1]
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { opts.default or "" })
  -- right_gravity false: text typed at column 0 goes after the prompt, not before it.
  vim.api.nvim_buf_set_extmark(buf, vim.api.nvim_create_namespace("user.dap.input"), 0, 0, {
    virt_text = { { opts.prompt or "", "Comment" } },
    virt_text_pos = "inline",
    right_gravity = false,
  })
  local complete = opts.completion and opts.completion:match("^customlist,(.+)$")
  if complete then
    vim.b[buf].user_input_complete = complete
    vim.bo[buf].omnifunc = "v:lua.Utils.dap.input_omnifunc"
  end
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "win",
    win = parent,
    bufpos = { vim.api.nvim_win_get_cursor(parent)[1] - 1, 0 },
    row = 0,
    col = 0,
    width = math.max(info.width - info.textoff, 1),
    height = 1,
    style = "minimal",
  })
  vim.wo[win].winhighlight = "NormalFloat:CursorLine"

  local done = false
  ---@param value string?
  local function finish(value)
    if done then
      return
    end
    done = true
    vim.cmd.stopinsert()
    pcall(vim.api.nvim_win_close, win, true)
    if vim.api.nvim_win_is_valid(parent) then
      vim.api.nvim_set_current_win(parent)
    end
    -- After the mapping returns and insert mode ends, as an async vim.ui.input would.
    vim.schedule(function()
      on_confirm(value)
    end)
  end
  local function confirm()
    finish(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1])
  end
  local function cancel()
    finish(nil)
  end
  vim.keymap.set({ "n", "i" }, "<CR>", confirm, { buffer = buf, desc = "Confirm" })
  vim.keymap.set({ "n", "i" }, "<C-c>", cancel, { buffer = buf, desc = "Cancel" })
  vim.keymap.set("n", "<Esc>", cancel, { buffer = buf, desc = "Cancel" })
  vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = cancel })
  vim.cmd.startinsert { bang = true }
end

--- Routes vim.ui.input to M.inline_input while an nvim-dap-view window is current (adding, editing and setting
--- watches, setting a variable, the threads filter); everywhere else the input already in place (Snacks.input)
--- answers. vim.ui.input is Neovim's hook for replacing prompts, and dap-view has no option of its own for this.
function M.wrap_input()
  local fallback = vim.ui.input
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.input = function(opts, on_confirm)
    if view_filetypes[vim.bo.filetype] then
      return M.inline_input(opts or {}, on_confirm)
    end
    return fallback(opts, on_confirm)
  end
end

--- Asks for a condition, then sets a conditional breakpoint on the cursor line. An empty answer sets nothing.
function M.conditional_breakpoint()
  vim.ui.input({ prompt = "Breakpoint condition: " }, function(condition)
    if condition and condition ~= "" then
      require("dap").set_breakpoint(condition)
    end
  end)
end

--- Mason's codelldb, started as a server on a free port. The executable itself, not Mason's codelldb.cmd shim, so no
--- cmd.exe sits between nvim-dap and the adapter. rustaceanvim finds the same install for Rust.
---@return dap.ServerAdapter
function M.codelldb_adapter()
  local exe = Utils.is_win() and "codelldb.exe" or "codelldb"
  return {
    type = "server",
    port = "${port}",
    executable = {
      command = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "packages", "codelldb", "extension", "adapter", exe),
      args = { "--port", "${port}" },
      -- nvim-dap's wiki: codelldb on Windows must not be detached.
      detached = not Utils.is_win(),
    },
  }
end

---@class utils.dap.Target : utils.cmake.Executable
---@field preset string configure preset whose build folder makes it

--- The executables of every configure preset's build of the project around `dir`, from CMake's file API replies
--- (lua/utils/cmake.lua). A preset not configured since the query was written has no reply and adds nothing.
---@param dir string
---@return utils.dap.Target[] targets, string? root
function M.cmake_targets(dir)
  local cmake = Utils.cmake
  local root = cmake.root(dir)
  if not root then
    return {}, nil
  end
  local targets = {}
  local by_name = cmake.presets(root, "configurePresets")
  for _, preset in ipairs(cmake.names(root, "configurePresets")) do
    local build_dir = cmake.binary_dir(root, preset, by_name)
    for _, exe in ipairs(build_dir and cmake.executables(build_dir) or {}) do
      table.insert(targets, vim.tbl_extend("force", exe, { preset = preset }))
    end
  end
  return targets, root
end

--- "app (x64-debug)", with the configuration when the build has several: "app (vs, Debug)".
---@param target utils.dap.Target
---@return string
function M.target_label(target)
  local where = target.multi_config and (target.preset .. ", " .. target.config) or target.preset
  return string.format("%s (%s)", target.name, where)
end

--- The CMake target config's `program`: pick a target, build it in an overseer task, then hand nvim-dap its path.
--- Runs as a coroutine that resumes nvim-dap's, the async form nvim-dap documents for config functions; dap.ABORT
--- cancels the launch. nvim-dap keeps the resolved path, so a restart (Ctrl+Shift+F5) reuses it without building.
---@return thread
function M.cmake_program()
  return coroutine.create(function(dap_run_co)
    local function resume(value)
      -- Overseer completes tasks from a job callback: back on the main loop before nvim-dap continues.
      vim.schedule(function()
        coroutine.resume(dap_run_co, value)
      end)
    end
    local dir = vim.fn.expand("%:p:h")
    local targets, root = M.cmake_targets(dir ~= "" and dir or vim.fn.getcwd())
    if not root or #targets == 0 then
      vim.notify(
        root and "No CMake targets yet: configure a preset with <leader>or, then start debugging again"
          or "No CMakePresets.json here: use the Executable path config",
        vim.log.levels.WARN
      )
      return resume(require("dap").ABORT)
    end
    vim.ui.select(targets, { prompt = "Debug target", format_item = M.target_label }, function(target)
      if not target then
        return resume(require("dap").ABORT)
      end
      local overseer = require("overseer")
      local task = overseer.new_task(Utils.overseer.build_target_task(root, target.preset, target))
      task:subscribe("on_complete", function(_, status)
        resume(status == overseer.STATUS.SUCCESS and target.path or require("dap").ABORT)
        return true -- unsubscribe
      end)
      task:start()
    end)
  end)
end

--- Asks for an executable, as main's only config did.
---@return string|dap.Abort
local function executable_path()
  local path = vim.fn.input { prompt = "Path to executable: ", default = vim.fn.getcwd() .. "/", completion = "file" }
  return path ~= "" and path or require("dap").ABORT
end

--- Launch configs for C and C++, both under codelldb.
---@return dap.Configuration[]
function M.cpp_configurations()
  return {
    {
      name = "CMake target",
      type = "codelldb",
      request = "launch",
      program = M.cmake_program,
      cwd = "${workspaceFolder}",
    },
    {
      name = "Executable path",
      type = "codelldb",
      request = "launch",
      program = executable_path,
      cwd = "${workspaceFolder}",
    },
  }
end

-- Xdebug connects here: xdebug.client_port in php.ini must match.
M.xdebug_port = 9003

--- `-c <php-debug.ini>` when a php-debug.ini sits next to the php on PATH, else nothing. At work, the ionCube Loader
--- in php.ini crashes PHP once Xdebug's debugger is on, and the project needs ionCube, so debug runs use a copy of
--- php.ini without it (Brent keeps the two in step).
---@return string[]
function M.php_ini_args()
  local php = vim.fn.exepath("php")
  local ini = php ~= "" and vim.fs.joinpath(vim.fs.dirname(php), "php-debug.ini") or nil
  return ini and vim.uv.fs_stat(ini) and { "-c", ini } or {}
end

--- Mason's php-debug-adapter (vscode-php-debug), run with node directly rather than through Mason's .cmd shim.
---@return dap.ExecutableAdapter
function M.php_adapter()
  return {
    type = "executable",
    command = "node",
    args = {
      vim.fs.joinpath(
        vim.fn.stdpath("data"),
        "mason",
        "packages",
        "php-debug-adapter",
        "extension",
        "out",
        "phpDebug.js"
      ),
    },
  }
end

--- PHP configs. For the CakePHP app, start the server with cake.bat and the debug lines in its ini, then listen: each
--- request connects. "Serve and listen", which ran `php -S` itself without the cake shell in front, is gone: watches
--- raised PHP errors on the next page there, and never did with cake.bat.
---@return dap.Configuration[]
function M.php_configurations()
  return {
    -- No program: the adapter only waits for Xdebug to connect, from the server cake.bat started.
    { name = "Listen for Xdebug", type = "php", request = "launch", port = M.xdebug_port },
    {
      name = "Run this file",
      type = "php",
      request = "launch",
      program = "${file}",
      cwd = "${fileDirname}",
      port = M.xdebug_port,
      -- Debugger on for this run only, whatever php.ini says; it starts at once, without a trigger. A function, so
      -- php-debug.ini is looked for when the config starts.
      runtimeArgs = function()
        return vim.list_extend(M.php_ini_args(), {
          "-dxdebug.mode=debug",
          "-dxdebug.start_with_request=yes",
          "-dxdebug.client_port=" .. M.xdebug_port,
        })
      end,
    },
  }
end

--- Adapters and configurations for C, C++ and PHP, the signs and the stopped-line highlight, and the listeners that
--- keep M.stopped. Run from nvim-dap's config (lua/plugins/dap/nvim-dap.lua). nvim-dap-view opens and closes itself
--- with a session (its auto_toggle).
function M.setup()
  local dap = require("dap")
  dap.adapters.codelldb = M.codelldb_adapter()
  dap.configurations.c = M.cpp_configurations()
  dap.configurations.cpp = M.cpp_configurations()
  dap.adapters.php = M.php_adapter()
  dap.configurations.php = M.php_configurations()

  vim.api.nvim_set_hl(0, "DapStoppedLine", { default = true, link = "Visual" })
  for name, sign in pairs(Utils.ui.icons.dap) do
    sign = type(sign) == "table" and sign or { sign }
    vim.fn.sign_define(
      "Dap" .. name,
      { text = sign[1], texthl = sign[2] or "DiagnosticInfo", linehl = sign[3], numhl = sign[3] }
    )
  end
  dap.listeners.on_session["user.dap"] = M.on_session
  -- A step clears the stopped thread too, but the stop that follows sets it again; updating on steps would only
  -- flicker K.
  for _, event in ipairs { "event_stopped", "event_continued", "event_terminated", "event_exited", "continue" } do
    dap.listeners.after[event]["user.dap"] = M.update_stopped
  end
end

return M
