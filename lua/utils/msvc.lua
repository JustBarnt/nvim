-- The MSVC toolchain environment from vcvarsall.bat, which Visual Studio and its Developer Command Prompt set up
-- before running compilers. Used by clangd (only the variables it reads) and by overseer's CMake tasks (the whole
-- environment, so cl.exe and link.exe run).

---@class utils.msvc
local M = {}

---@class utils.msvc.Opts
---@field install? string Visual Studio install folder ("C:/Program Files/Microsoft Visual Studio/18/Community"). Default: the newest, from vswhere
---@field toolset? string MSVC toolset version ("14.44" or "14.44.35207"), passed as -vcvars_ver. Default: the install's newest

---@type string|false|nil
local latest_path

--- vcvarsall.bat's path in an install, with backslashes, for the cmd.exe command line it goes into.
---@param install string
---@return string
local function install_vcvarsall(install)
  return (vim.fs.joinpath(install, "VC/Auxiliary/Build/vcvarsall.bat"):gsub("/", "\\"))
end

--- vswhere.exe, which the Visual Studio installer puts in the same place for every version.
---@return string
function M.vswhere()
  return vim.fs.joinpath(
    vim.env["ProgramFiles(x86)"] or "C:/Program Files (x86)",
    "Microsoft Visual Studio/Installer/vswhere.exe"
  )
end

--- vcvarsall.bat of `install`, or of the newest Visual Studio with the C++ tools (found with vswhere, cached).
---@param install? string
---@return string?
function M.vcvarsall(install)
  if install then
    local path = install_vcvarsall(install)
    return vim.uv.fs_stat(path) and path or nil
  end
  if latest_path ~= nil then
    return latest_path or nil
  end
  latest_path = false
  local found = vim
    .system({
      M.vswhere(),
      "-latest",
      "-products",
      "*",
      "-requires",
      "Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
      "-property",
      "installationPath",
    }, { text = true })
    :wait()
  local install = found.code == 0 and vim.trim(found.stdout or "") or ""
  if install == "" then
    vim.notify("MSVC: vswhere found no Visual Studio with the C++ tools", vim.log.levels.WARN)
    return nil
  end
  latest_path = install_vcvarsall(install)
  return latest_path
end

--- The batch line that sets up the environment. `|| exit /b 1` makes a failed vcvarsall.bat (a toolset that is
--- no longer installed) fail the script, rather than run the next line in a half-set-up environment.
---@param arg string
---@param opts? utils.msvc.Opts
---@return string?
function M.call_line(arg, opts)
  opts = opts or {}
  local vcvars = M.vcvarsall(opts.install)
  if not vcvars then
    return nil
  end
  local ver = opts.toolset and (" -vcvars_ver=" .. opts.toolset) or ""
  return string.format('call "%s" %s%s >nul || exit /b 1', vcvars, arg, ver)
end

-- Windows' names for this machine's processor, as vcvarsall.bat names them.
local host_names = { AMD64 = "x64", ARM64 = "arm64", x86 = "x86" }

--- The vcvarsall.bat argument for building for `target` on this machine: the target alone when it matches the
--- host ("x64"), else host_target ("x64_arm64": ARM64 binaries built on an x64 machine).
---@param target string "x64", "arm64" or "x86"
---@param host? string defaults to this machine
---@return string
function M.arg(target, host)
  host = host or host_names[vim.env.PROCESSOR_ARCHITECTURE or ""] or "x64"
  target = target:lower()
  return host == target and target or (host .. "_" .. target)
end

--- Parses `set` output into a table. Names can hold `_` and `(`, as in ProgramFiles(x86) and VSCMD_ARG_TGT_ARCH.
---@param output string
---@return table<string, string>
function M.parse_set(output)
  local env = {}
  for line in output:gmatch("[^\r\n]+") do
    local name, value = line:match("^([^=]+)=(.*)$")
    if name then
      env[name] = value
    end
  end
  return env
end

---@type table<string, table<string, string>|false>
local env_cache = {}

--- The whole environment vcvarsall.bat sets up for `arg`. Cached per argument, install and toolset. Runs a
--- temporary batch file rather than `cmd /c "...vcvarsall.bat" x64 && set`, because cmd's rules for quotes inside /c
--- break on the path's spaces.
---@param arg string vcvarsall.bat argument (see M.arg)
---@param opts? utils.msvc.Opts
---@return table<string, string>?
function M.env(arg, opts)
  opts = opts or {}
  local key = table.concat({ arg, opts.install or "", opts.toolset or "" }, "|")
  if env_cache[key] ~= nil then
    return env_cache[key] or nil
  end
  env_cache[key] = false
  local call = M.call_line(arg, opts)
  if not call then
    return nil
  end
  local script = vim.fn.tempname() .. ".bat"
  vim.fn.writefile({ "@echo off", call, "set" }, script)
  local result = vim.system({ "cmd.exe", "/d", "/c", script }, { text = true }):wait()
  os.remove(script)
  if result.code ~= 0 then
    return nil
  end
  local env = M.parse_set(result.stdout or "")
  env_cache[key] = env
  return env
end

--- A word quoted for cmd.exe when it holds a space, quote or a character cmd.exe treats specially (& | < > ^).
--- Inside quotes cmd.exe reads those literally, and a quote is written as two.
---@param word string
---@return string
local function quote(word)
  return word:find('[%s"&|<>^]') and ('"' .. word:gsub('"', '""') .. '"') or word
end

--- A command that runs `cmd` inside vcvarsall.bat's environment, as a Developer Command Prompt would: a batch file
--- that calls vcvarsall.bat, then the command. cmd.exe sets the environment up itself, so no environment table is
--- passed to the process (passing vcvars' environment as a table broke starting clangd at work). The batch file is
--- kept in Neovim's cache folder, named after its content, so the same command reuses it.
---@param cmd string[]
---@param arg string vcvarsall.bat argument (see M.arg)
---@param opts? utils.msvc.Opts
---@return string[]? cmd nil when Visual Studio is not found
function M.wrap(cmd, arg, opts)
  local call = M.call_line(arg, opts)
  if not call then
    return nil
  end
  local lines = {
    "@echo off",
    call,
    table.concat(vim.tbl_map(quote, cmd), " "),
    "exit /b %errorlevel%",
  }
  local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "msvc")
  vim.fn.mkdir(dir, "p")
  local script = vim.fs.joinpath(dir, vim.fn.sha256(table.concat(lines, "\n")):sub(1, 16) .. ".bat")
  vim.fn.writefile(lines, script)
  return { "cmd.exe", "/d", "/c", (script:gsub("/", "\\")) }
end

return M
