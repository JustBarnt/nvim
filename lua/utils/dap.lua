-- Debugger setup: signs, the stopped-line highlight, step keys that exist only while the debugger is stopped, and
-- the adapters and launch configs per language (C, C++ and PHP here). C# is easy-dotnet's own
-- (lua/plugins/lsp/easy-dotnet.lua).

---@class utils.dap
local M = {}

-- On the arrows while a thread is stopped; otherwise the arrows move the cursor.
---@type { [1]: string, [2]: string, [3]: string }[] lhs, nvim-dap function, description
M.session_keys = {
  { "<Down>", "step_over", "Step Over" },
  { "<Right>", "step_into", "Step Into" },
  { "<Left>", "step_out", "Step Out" },
  { "<Up>", "restart_frame", "Restart Frame" },
}

local mapped = false

--- Maps the step keys, or removes them.
---@param on boolean
function M.set_step_keys(on)
  if on and not mapped then
    for _, key in ipairs(M.session_keys) do
      vim.keymap.set("n", key[1], function()
        require("dap")[key[2]]()
      end, { desc = key[3] })
    end
    mapped = true
  elseif not on and mapped then
    for _, key in ipairs(M.session_keys) do
      pcall(vim.keymap.del, "n", key[1])
    end
    mapped = false
  end
end

--- Whether any of the sessions, or their child sessions, has a stopped thread: the only time stepping works.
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

--- Maps the step keys while a thread is stopped and removes them otherwise. Keyed to a session being open, they
--- outlived the stop: PHP's "Listen for Xdebug" session stays open between requests, and a step with nothing
--- stopped failed. nvim-dap sets stopped_thread_id on a stop and clears it on continue, a step, or
--- event_continued; the listeners in M.setup call this after each.
function M.update_step_keys()
  M.set_step_keys(M.any_stopped(require("dap").sessions()))
end

--- nvim-dap's on_session listener, which also fires when the last session ends.
---@param _ dap.Session?
---@param _new dap.Session?
function M.on_session(_, _new)
  M.update_step_keys()
end

--- The window in this tab showing an nvim-dap-ui element, found by filetype: dapui_<element>, except the REPL,
--- which is nvim-dap's own dap-repl buffer.
---@param element string
---@return integer?
local function element_window(element)
  local filetype = element == "repl" and "dap-repl" or "dapui_" .. element
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == filetype then
      return win
    end
  end
end

--- Goes to one nvim-dap-ui element: its window in the layout, opening the layout first when it's closed. An element
--- the layout doesn't hold opens in a float.
---@param element "scopes"|"watches"|"stacks"|"breakpoints"|"repl"|"console"
function M.show(element)
  local dapui = require("dapui")
  if not element_window(element) then
    dapui.open()
  end
  local win = element_window(element)
  if win then
    vim.api.nvim_set_current_win(win)
  else
    dapui.float_element(element, { enter = true })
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
--- cancels the launch. nvim-dap keeps the resolved path, so a restart (<leader>dr) reuses it without building.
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

--- Adapters and configurations for C, C++ and PHP, the signs and the stopped-line highlight, the listeners for the
--- step keys, and the listeners that open and close nvim-dap-ui. Run from nvim-dap's config
--- (lua/plugins/dap/nvim-dap.lua).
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
  -- A step clears the stopped thread too, but the stop that follows maps the keys again; updating on steps would
  -- only flicker them.
  for _, event in ipairs { "event_stopped", "event_continued", "event_terminated", "event_exited", "continue" } do
    dap.listeners.after[event]["user.dap"] = M.update_step_keys
  end

  -- nvim-dap-ui opens with a session and closes when it ends, as its README sets it up.
  local open, close = M.open_ui, M.close_ui
  dap.listeners.before.attach["user.dapui"] = open
  dap.listeners.before.launch["user.dapui"] = open
  dap.listeners.before.event_terminated["user.dapui"] = close
  dap.listeners.before.event_exited["user.dapui"] = close
end

--- nvim-dap's listener when a session attaches or launches: opens nvim-dap-ui.
function M.open_ui()
  require("dapui").open()
end

--- nvim-dap's listener when a session ends: closes nvim-dap-ui.
function M.close_ui()
  require("dapui").close()
end

return M
