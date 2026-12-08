-- Overseer templates for what overseer cannot discover itself. Node scripts, cargo, just, make and the like come
-- from overseer's own providers; dotnet from easy-dotnet.

local cmake = require("utils.cmake")

---@class utils.overseer
local M = {}

--- The command for a preset, run inside vcvarsall.bat's environment when its configure preset needs MSVC. Without
--- that, CMake picks whatever compiler is first on PATH (MinGW's on Brent's machines), and Waku's CMakeLists stops.
---@param root string
---@param configure_preset string?
---@param cmd string[]
---@return string[]
function M.cmake_cmd(root, configure_preset, cmd)
  local arch = configure_preset and cmake.msvc_arch(root, configure_preset)
  if not arch then
    return cmd
  end
  -- When Visual Studio isn't found, msvc.wrap has already warned; run CMake plainly so its own error shows.
  return require("utils.msvc").wrap(cmd, require("utils.msvc").arg(arch)) or cmd
end

-- Errors to quickfix, and the quickfix cursor kept where it was when the task finishes
-- (lua/overseer/component/user/qf_keep_cursor.lua).
local cmake_components = {
  { "on_output_quickfix", open = true },
  "user.qf_keep_cursor",
  "default",
}

--- A ready-to-run template: no params, so overseer runs it without opening its form.
---@param name string
---@param root string
---@param configure_preset string?
---@param cmd string[]
---@param configures? boolean the task configures `configure_preset`'s build folder
---@return overseer.TemplateDefinition
local function cmake_task(name, root, configure_preset, cmd, configures)
  return {
    name = name,
    builder = function()
      -- The debugger's CMake target list (utils/dap.lua) comes from this query's reply, which CMake writes only
      -- when the query existed before it configured.
      local build_dir = configures and configure_preset and cmake.binary_dir(root, configure_preset)
      if build_dir then
        cmake.query_codemodel(build_dir)
      end
      return {
        cmd = M.cmake_cmd(root, configure_preset, cmd),
        cwd = root,
        components = cmake_components,
      }
    end,
  }
end

--- One entry per preset, so overseer's picker lists them all and filters as you type. A form with an enum field
--- would only offer the presets through completion, after you start typing.
---@param dir string
---@return overseer.TemplateDefinition[]|string
function M.cmake_tasks(dir)
  local root = cmake.root(dir)
  if not root then
    return "No CMakePresets.json or CMakeUserPresets.json"
  end
  -- Names put the preset in parentheses after the action, as the debugger's target builds do (build_target_task).
  local tasks = {}
  for _, preset in ipairs(cmake.names(root, "configurePresets")) do
    table.insert(
      tasks,
      cmake_task("cmake configure (" .. preset .. ")", root, preset, { "cmake", "--preset", preset }, true)
    )
    -- CMake picks the compiler once per build folder and keeps it in CMakeCache.txt, so changing compilers (MinGW
    -- to MSVC) needs a fresh cache. A separate entry: --fresh also drops cache values set by hand.
    table.insert(
      tasks,
      cmake_task(
        "cmake configure --fresh (" .. preset .. ")",
        root,
        preset,
        { "cmake", "--preset", preset, "--fresh" },
        true
      )
    )
  end
  -- --build takes build presets, not configure presets: main offered configure presets here.
  for _, preset in ipairs(cmake.names(root, "buildPresets")) do
    table.insert(
      tasks,
      cmake_task(
        "cmake build (" .. preset .. ")",
        root,
        cmake.build_configure_preset(root, preset),
        { "cmake", "--build", "--preset", preset }
      )
    )
  end
  return tasks
end

--- A task that builds one target in a configure preset's build folder, for the debugger to launch afterwards. Builds
--- the folder directly: a project may have no build preset for the configure preset.
---@param root string
---@param preset string configure preset
---@param exe utils.cmake.Executable
---@return overseer.TaskDefinition
function M.build_target_task(root, preset, exe)
  local cmd = { "cmake", "--build", cmake.binary_dir(root, preset) or "", "--target", exe.name }
  if exe.multi_config then
    vim.list_extend(cmd, { "--config", exe.config })
  end
  -- Named like the debugger's target picker, so builds of two configurations don't look alike in the task list.
  local where = exe.multi_config and (preset .. ", " .. exe.config) or preset
  return {
    name = string.format("cmake build %s (%s)", exe.name, where),
    cmd = M.cmake_cmd(root, preset, cmd),
    cwd = root,
    components = cmake_components,
  }
end

M.CAKE_SERVER = "cake server (debug)"

--- A CakePHP 2 app under `dir`, one folder down, known by its `Console\cake.bat`, whatever the app folder is called
--- (Brent's is `Application`). Returns the app folder.
---@param dir string
---@return string?
function M.cake_app(dir)
  for name, kind in vim.fs.dir(dir) do
    local app = kind == "directory" and vim.fs.joinpath(dir, name)
    if app and vim.uv.fs_stat(vim.fs.joinpath(app, "Console", "cake.bat")) then
      return app
    end
  end
end

--- CakePHP's built-in server with Xdebug's debugger on, for every request. `cake server` only runs this same command
--- (ServerShell::main), but as a second PHP process under the cake shell: -d flags can't reach it, and with the debugger
--- on through php.ini the shell connects as well. Run directly, it is one process and the flags apply to it alone, so
--- php.ini can keep `xdebug.mode = off` for every other PHP run. With a php-debug.ini next to php, it runs with that
--- instead of php.ini (Utils.dap.php_ini_args).
---@param dir string the project root, where the task runs
---@param app string
---@return overseer.TaskDefinition
function M.cake_server_task(dir, app)
  local webroot = vim.fs.joinpath(app, "webroot")
  local cmd = { "php" }
  vim.list_extend(cmd, Utils.dap.php_ini_args())
  return {
    name = M.CAKE_SERVER,
    cmd = vim.list_extend(cmd, {
      "-d",
      "xdebug.mode=debug",
      "-d",
      "xdebug.start_with_request=yes",
      "-d",
      "xdebug.client_host=127.0.0.1",
      "-d",
      "xdebug.client_port=" .. Utils.dap.xdebug_port,
      "-S",
      "127.0.0.1:80",
      "-t",
      webroot,
      vim.fs.joinpath(webroot, "index.php"),
    }),
    cwd = dir,
  }
end

--- The CakePHP tasks for `dir`'s app. With no app, a string instead: overseer shows it as the provider's message,
--- saying why there are no Cake tasks.
---@param dir string
---@return overseer.TemplateDefinition[]|string
function M.cake_tasks(dir)
  local app = M.cake_app(dir)
  if not app then
    return "No <app>\\Console\\cake.bat"
  end
  return {
    {
      name = M.CAKE_SERVER,
      builder = function()
        return M.cake_server_task(dir, app)
      end,
    },
  }
end

--- MSBuild for the current buffer's solution (vcxproj.solution_for: the one the statusline shows, so a library inside
--- a bigger solution builds the bigger one), else the solutions around `dir`: build, rebuild and clean. Like Visual
--- Studio's Build menu, only for the active configuration: the solution configuration that builds the one
--- :VcxprojDatabase remembered (vcxproj.solution_configuration). Until one is picked, or when the solution has none
--- that builds it, every configuration is listed. Errors go to quickfix like CMake's (GenerateFullPaths, so their
--- paths open from anywhere).
---@param dir string
---@return overseer.TemplateDefinition[]|string
function M.msbuild_tasks(dir)
  local vcxproj = require("utils.vcxproj")
  local current = vcxproj.solution_for(0)
  local solutions = current and { current } or vcxproj.find(dir)
  if #solutions == 0 then
    return "No .slnx, .sln or .vcxproj"
  end
  local msbuild = vcxproj.msbuild()
  if not msbuild then
    return "No Visual Studio with MSBuild"
  end
  local tasks = {}
  for _, solution in ipairs(solutions) do
    local remembered = vcxproj.remembered(solution)
    local active = remembered and vcxproj.solution_configuration(solution, remembered)
    local configs = active and { active } or vcxproj.solution_configurations(solution)
    for _, config in ipairs(configs) do
      local configuration, platform = config:match("^(.-)|(.+)$")
      for _, action in ipairs { "Build", "Rebuild", "Clean" } do
        table.insert(tasks, {
          name = ("msbuild %s %s (%s)"):format(action:lower(), vim.fs.basename(solution), config),
          builder = function()
            return {
              cmd = {
                msbuild,
                solution,
                "-nologo",
                "-m",
                "-v:minimal",
                "-t:" .. action,
                "-p:Configuration=" .. configuration,
                "-p:Platform=" .. platform,
                "-p:GenerateFullPaths=true",
              },
              cwd = vim.fs.dirname(solution),
              components = cmake_components,
            }
          end,
        })
      end
    end
  end
  return tasks
end

--- One entry per local branch, as for CMake presets: the picker lists them all. Branches checked out in a worktree
--- are left out.
---@param dir string
---@return overseer.TemplateDefinition[]|string
function M.checkout_tasks(dir)
  -- %(worktreepath) is set for a branch checked out in any worktree: this one's current branch, and e.g. main checked
  -- out in ~/.config/nvim, which git refuses to check out a second time. A tab can't be in a branch name.
  -- pcall: vim.system throws when `dir` is gone.
  local ok, proc = pcall(
    vim.system,
    { "git", "branch", "--format=%(worktreepath)\t%(refname:short)" },
    { cwd = dir, text = true }
  )
  local result = ok and proc:wait() or nil
  if not result or result.code ~= 0 then
    return "Not a git repository"
  end
  local tasks = {}
  for line in vim.gsplit(result.stdout or "", "\n", { trimempty = true }) do
    local worktree, branch = line:match("^(.-)\t(.+)$")
    if branch and worktree == "" then
      table.insert(tasks, {
        name = "git checkout " .. branch,
        builder = function()
          return { cmd = { "git", "checkout", branch }, cwd = dir }
        end,
      })
    end
  end
  return tasks
end

M.templates = {
  {
    name = "cmake",
    generator = function(opts)
      return M.cmake_tasks(opts.dir)
    end,
  },
  {
    name = "git checkout",
    generator = function(opts)
      return M.checkout_tasks(opts.dir)
    end,
  },
  {
    name = "msbuild",
    generator = function(opts)
      return M.msbuild_tasks(opts.dir)
    end,
  },
  {
    name = "cake",
    generator = function(opts)
      return M.cake_tasks(opts.dir)
    end,
  },
}

--- Registers M.templates with overseer. Run from overseer's config, after overseer.setup.
function M.setup()
  local overseer = require("overseer")
  for _, template in ipairs(M.templates) do
    overseer.register_template(template)
  end
end

return M
