-- Overseer templates for what overseer cannot discover itself. Node scripts, cargo, just, make and the like come
-- from overseer's own providers; dotnet from easy-dotnet.

-- TODO: Manual check still open on Waku:
--       - <leader>or lists one configure and one build entry per CMake preset
--       - configure finds cl.exe from the MSVC environment, not MinGW's gcc first on PATH
--       - build finishes, errors land in quickfix and the cursor stays where it was (user.qf_keep_cursor)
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
---@return overseer.TemplateDefinition
local function cmake_task(name, root, configure_preset, cmd)
  return {
    name = name,
    builder = function()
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
  local tasks = {}
  for _, preset in ipairs(cmake.names(root, "configurePresets")) do
    table.insert(tasks, cmake_task("cmake configure " .. preset, root, preset, { "cmake", "--preset", preset }))
    -- CMake picks the compiler once per build folder and keeps it in CMakeCache.txt, so changing compilers (MinGW
    -- to MSVC) needs a fresh cache. A separate entry: --fresh also drops cache values set by hand.
    table.insert(
      tasks,
      cmake_task("cmake configure " .. preset .. " --fresh", root, preset, { "cmake", "--preset", preset, "--fresh" })
    )
  end
  -- --build takes build presets, not configure presets: main offered configure presets here.
  for _, preset in ipairs(cmake.names(root, "buildPresets")) do
    table.insert(
      tasks,
      cmake_task(
        "cmake build " .. preset,
        root,
        cmake.build_configure_preset(root, preset),
        { "cmake", "--build", "--preset", preset }
      )
    )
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
}

function M.setup()
  local overseer = require("overseer")
  for _, template in ipairs(M.templates) do
    overseer.register_template(template)
  end
end

return M
