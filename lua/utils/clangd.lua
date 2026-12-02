-- Gives clangd the right compile_commands.json and toolchain for a project, with no symlink or manual step.
-- Everything except vcvars_env only reads files, so tests can run it on fixture folders without a compiler.

-- TODO: Manual checks still open (verified on Waku so far: preset database, VS 2026 clangd, gd into headers).
--       Run them against a small CMake test project with these layouts:
--       - compile_commands.json at the project root, and in build/ directly
--       - a GCC/MinGW or clang build: --query-driver in the clangd log, system headers resolve
--       - no database: one notification naming :ClangdDatabase and <leader>cD, not one per file
--       - <leader>cD refuses a folder without compile_commands.json; the right folder restarts clangd with it
--       - the chosen folder survives a Neovim restart

---@class utils.clangd
local M = {}

---@param path string
---@return any?
local function read_json(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local content = file:read("*a")
  file:close()
  local ok, data = pcall(vim.json.decode, content)
  return ok and data or nil
end

---@param path string
---@return integer
local function mtime(path)
  local stat = vim.uv.fs_stat(path)
  return stat and stat.mtime.sec or 0
end

---@param dir string
---@return boolean
local function has_database(dir)
  return vim.uv.fs_stat(vim.fs.joinpath(dir, "compile_commands.json")) ~= nil
end

--- The folder among `dirs` whose compile_commands.json was written last: the build configured most recently.
---@param dirs string[]
---@return string?
local function newest(dirs)
  table.sort(dirs, function(a, b)
    return mtime(vim.fs.joinpath(a, "compile_commands.json")) > mtime(vim.fs.joinpath(b, "compile_commands.json"))
  end)
  return dirs[1]
end

--- Configure presets by name, from CMakeUserPresets.json first, then CMakePresets.json.
---@param root string
---@return table<string, table>
local function configure_presets(root)
  local by_name = {}
  for _, file in ipairs { "CMakeUserPresets.json", "CMakePresets.json" } do
    local data = read_json(vim.fs.joinpath(root, file))
    for _, preset in ipairs(type(data) == "table" and data.configurePresets or {}) do
      if type(preset) == "table" and preset.name and not by_name[preset.name] then
        by_name[preset.name] = preset
      end
    end
  end
  return by_name
end

--- A preset's binaryDir, following `inherits` to the first parent that sets one.
---@param by_name table<string, table>
---@param preset table
---@param seen? table<string, boolean>
---@return string?
local function binary_dir(by_name, preset, seen)
  if preset.binaryDir then
    return preset.binaryDir
  end
  seen = seen or {}
  if seen[preset.name] then
    return nil
  end
  seen[preset.name] = true
  local parents = type(preset.inherits) == "string" and { preset.inherits } or preset.inherits or {}
  for _, name in ipairs(parents) do
    local parent = by_name[name]
    local dir = parent and binary_dir(by_name, parent, seen)
    if dir then
      return dir
    end
  end
end

--- Expands the CMake preset macros a binaryDir uses. ${presetName} is the preset being configured, even when the
--- binaryDir comes from a parent.
---@param dir string
---@param root string
---@param preset_name string
---@return string
local function expand(dir, root, preset_name)
  local macros = {
    sourceDir = root,
    sourceParentDir = vim.fs.dirname(root),
    sourceDirName = vim.fs.basename(root),
    presetName = preset_name,
  }
  dir = dir:gsub("%${(%w+)}", function(name)
    return macros[name]
  end)
  dir = dir:gsub("%$env{([%w_]+)}", function(name)
    return vim.env[name] or ""
  end)
  if not vim.fs.normalize(dir):match("^%a:/") and not vim.startswith(dir, "/") then
    dir = vim.fs.joinpath(root, dir)
  end
  return vim.fs.normalize(dir)
end

-- Database folders chosen with :ClangdDatabase, per project root. Kept in the state folder, not the project, so it
-- works in repos you don't own and never shows in git status. A field so tests can point it at a temporary file.
M.store_file = vim.fs.joinpath(vim.fn.stdpath("state"), "clangd-databases.json")

--- Store key for a root: Windows paths compare without case.
---@param root string
---@return string
local function store_key(root)
  local key = vim.fs.normalize(root)
  return vim.fn.has("win32") == 1 and key:lower() or key
end

---@return table<string, string>
local function read_store()
  local data = read_json(M.store_file)
  return type(data) == "table" and data or {}
end

--- The database folder saved for a root, if any.
---@param root string
---@return string?
function M.saved(root)
  return read_store()[store_key(root)]
end

--- Saves the database folder for a root. Refuses a folder without compile_commands.json.
---@param root string
---@param dir string
---@return boolean ok, string? err
function M.save(root, dir)
  dir = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(dir), ":p")):gsub("/$", "")
  if not has_database(dir) then
    return false, "no compile_commands.json in " .. dir
  end
  local store = read_store()
  store[store_key(root)] = dir
  vim.fn.mkdir(vim.fs.dirname(M.store_file), "p")
  vim.fn.writefile({ vim.json.encode(store) }, M.store_file)
  return true
end

--- Finds the folder with the project's compile_commands.json, in this order:
---   0. the folder saved for this root with :ClangdDatabase
---   1. the root, then root/build (the two places clangd searches by itself)
---   2. the binaryDir of each CMake configure preset; the newest database wins
---   3. any build*/<name>/ or out/<name>/ or out/build/<name>/ folder; the newest database wins
---@param root string project root
---@return string? dir
function M.find_database(root)
  root = vim.fs.normalize(root)
  local saved = M.saved(root)
  if saved and has_database(saved) then
    return saved
  end
  for _, dir in ipairs { root, vim.fs.joinpath(root, "build") } do
    if has_database(dir) then
      return dir
    end
  end

  local from_presets = {}
  local by_name = configure_presets(root)
  for name, preset in pairs(by_name) do
    local dir = binary_dir(by_name, preset)
    if dir then
      dir = expand(dir, root, name)
      if has_database(dir) and not vim.list_contains(from_presets, dir) then
        table.insert(from_presets, dir)
      end
    end
  end
  if #from_presets > 0 then
    return newest(from_presets)
  end

  local found = {}
  for _, pattern in ipairs {
    "build*/*/compile_commands.json",
    "out/*/compile_commands.json",
    "out/build/*/compile_commands.json",
  } do
    for _, file in ipairs(vim.fn.glob(vim.fs.joinpath(root, pattern), false, true)) do
      table.insert(found, vim.fs.dirname(vim.fs.normalize(file)))
    end
  end
  return newest(found)
end

--- The compiler a compile_commands.json entry runs: arguments[1], or the first word of command (quoted or not).
---@param entry table
---@return string?
local function entry_compiler(entry)
  if type(entry.arguments) == "table" and entry.arguments[1] then
    return entry.arguments[1]
  end
  if type(entry.command) == "string" then
    local command = vim.trim(entry.command)
    return command:match('^"([^"]+)"') or command:match("^(%S+)")
  end
end

---@class utils.clangd.Toolchain
---@field kind "msvc"|"gnu" msvc: cl.exe or clang-cl, needs vcvarsall's environment. gnu: gcc, g++ or clang, use --query-driver
---@field compiler string full path when known, forward slashes

--- What compiler the build uses: the first entry of compile_commands.json, else CMAKE_CXX_COMPILER from
--- CMakeCache.txt in the same folder.
---@param dir string folder with compile_commands.json
---@return utils.clangd.Toolchain? toolchain, string? unknown the compiler found, when it is not one this recognizes
function M.detect_toolchain(dir)
  local compiler
  local entries = read_json(vim.fs.joinpath(dir, "compile_commands.json"))
  if type(entries) == "table" and type(entries[1]) == "table" then
    compiler = entry_compiler(entries[1])
  end
  if not compiler then
    local cache = io.open(vim.fs.joinpath(dir, "CMakeCache.txt"), "r")
    if cache then
      for line in cache:lines() do
        compiler = line:match("^CMAKE_CXX_COMPILER:%w+=(.+)$")
        if compiler then
          break
        end
      end
      cache:close()
    end
  end
  if not compiler or compiler == "" then
    return nil
  end

  compiler = vim.fs.normalize(compiler)
  -- A bare name (no folder) is resolved on PATH, so --query-driver gets a real path.
  if not compiler:find("/", 1, true) then
    local found = vim.fn.exepath(compiler)
    compiler = found ~= "" and vim.fs.normalize(found) or compiler
  end

  local name = vim.fs.basename(compiler):lower():gsub("%.exe$", "")
  if name == "cl" or name == "clang-cl" then
    return { kind = "msvc", compiler = compiler }
  end
  if name:match("g%+%+") or name:match("gcc") or name:match("clang") or name == "c++" or name == "cc" then
    return { kind = "gnu", compiler = compiler }
  end
  return nil, compiler
end

--- The vcvarsall.bat argument for an MSVC compiler path: ...\bin\Hostx64\x86\cl.exe is "x64_x86". Default x64.
---@param compiler string
---@return string
function M.vcvars_arch(compiler)
  local host, target = compiler:lower():match("host(%w+)/(%w+)/cl%.exe$")
  if not host then
    return "x64"
  end
  return host == target and target or (host .. "_" .. target)
end

--- The clangd that ships with the same Visual Studio install as an MSVC compiler, when that install has the C++ Clang
--- tools. A clangd older than the compiler's STL crashed on it: Visual Studio 2022's clangd 19 on Visual Studio
--- 2026's MSVC 14.52 headers with /std:c++latest (Waku). Matching the install keeps clangd as new as the headers.
---@param compiler string cl.exe or clang-cl path, forward slashes
---@return string?
function M.msvc_clangd(compiler)
  local candidates = {}
  local name = vim.fs.basename(compiler):lower()
  if name == "clang-cl.exe" or name == "clang-cl" then
    table.insert(candidates, vim.fs.joinpath(vim.fs.dirname(compiler), "clangd.exe"))
  end
  local install = compiler:match("^(.-)/[Vv][Cc]/[Tt]ools/[Mm][Ss][Vv][Cc]/")
  if install then
    table.insert(candidates, vim.fs.joinpath(install, "VC/Tools/Llvm/x64/bin/clangd.exe"))
    table.insert(candidates, vim.fs.joinpath(install, "VC/Tools/Llvm/bin/clangd.exe"))
  end
  for _, path in ipairs(candidates) do
    if vim.uv.fs_stat(path) then
      return path
    end
  end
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

-- The vcvarsall.bat variables clang's MSVC toolchain support reads: headers, libraries, and where Visual Studio and
-- the Windows SDK live. Only these reach clangd. Passing vcvars' whole environment replaced Neovim's, PATH included,
-- and starting clangd that way failed at work ("Unknown system error -1").
local toolchain_vars = {
  "INCLUDE",
  "EXTERNAL_INCLUDE",
  "LIB",
  "LIBPATH",
  "VCINSTALLDIR",
  "VCToolsInstallDir",
  "VCToolsVersion",
  "VSINSTALLDIR",
  "WindowsSdkDir",
  "WindowsSDKVersion",
  "WindowsSDKLibVersion",
  "UniversalCRTSdkDir",
  "UCRTVersion",
  "VSCMD_ARG_TGT_ARCH",
}

--- The toolchain variables out of a full `set` environment. Names compare without case, as Windows does.
---@param env table<string, string>
---@return table<string, string>
function M.toolchain_env(env)
  local by_lower = {}
  for name, value in pairs(env) do
    by_lower[name:lower()] = value
  end
  local picked = {}
  for _, name in ipairs(toolchain_vars) do
    picked[name] = by_lower[name:lower()]
  end
  return picked
end

---@type table<string, table<string, string>|false>
local env_cache = {}

--- The environment vcvarsall.bat sets up, for running clangd against an MSVC build. Cached per architecture.
--- Runs a temporary batch file rather than `cmd /c "...vcvarsall.bat" x64 && set`, because cmd's rules for quotes
--- inside /c break on the path's spaces.
---@param arch string vcvarsall.bat argument, from vcvars_arch
---@return table<string, string>?
function M.vcvars_env(arch)
  if env_cache[arch] ~= nil then
    return env_cache[arch] or nil
  end
  env_cache[arch] = false

  local vswhere = vim.fs.joinpath(
    vim.env["ProgramFiles(x86)"] or "C:/Program Files (x86)",
    "Microsoft Visual Studio/Installer/vswhere.exe"
  )
  local found = vim
    .system({
      vswhere,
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
    vim.notify("clangd: vswhere found no Visual Studio with the C++ tools", vim.log.levels.WARN)
    return nil
  end

  local vcvars = vim.fs.joinpath(install, "VC/Auxiliary/Build/vcvarsall.bat"):gsub("/", "\\")
  local script = vim.fn.tempname() .. ".bat"
  vim.fn.writefile({ "@echo off", string.format('call "%s" %s >nul', vcvars, arch), "set" }, script)
  local result = vim.system({ "cmd.exe", "/d", "/c", script }, { text = true }):wait()
  os.remove(script)
  if result.code ~= 0 then
    vim.notify("clangd: vcvarsall.bat failed: " .. (result.stderr or ""), vim.log.levels.WARN)
    return nil
  end

  local env = M.toolchain_env(M.parse_set(result.stdout or ""))
  env_cache[arch] = env
  return env
end

--- Whether the project's .clangd already names a compilation database, which then wins over ours.
---@param root string
---@return boolean
function M.has_clangd_database_setting(root)
  local file = io.open(vim.fs.joinpath(root, ".clangd"), "r")
  if not file then
    return false
  end
  local content = file:read("*a")
  file:close()
  return content:find("CompilationDatabase", 1, true) ~= nil
end

---@type table<string, boolean>
local notified = {}

--- One notification per root and session, so opening ten files of a project does not repeat it.
---@param root string
---@param message string
local function notify_once(root, message)
  local key = store_key(root)
  if notified[key] then
    return
  end
  notified[key] = true
  vim.notify(message, vim.log.levels.WARN)
end

--- clangd's arguments and environment for a project root. When the database or the compiler cannot be worked out,
--- clangd still starts, and a notification says what to do.
---@param root string
---@param base string[] clangd command and its usual flags
---@return string[] cmd, table<string, string>? env
function M.command(root, base)
  local cmd = vim.deepcopy(base)
  -- The full path, found on Neovim's own PATH, so starting clangd never searches a PATH (see toolchain_vars).
  local exe = vim.fn.exepath(cmd[1])
  if exe ~= "" then
    cmd[1] = vim.fs.normalize(exe)
  end
  local dir = M.find_database(root)
  if not dir then
    -- A .clangd CompilationDatabase setting is the user's own answer; clangd reads it without help.
    if not M.has_clangd_database_setting(root) then
      notify_once(
        root,
        ("clangd: no compile_commands.json found for %s. Run :ClangdDatabase (or <leader>cD) to choose its folder."):format(
          root
        )
      )
    end
    return cmd, nil
  end
  if not M.has_clangd_database_setting(root) then
    table.insert(cmd, "--compile-commands-dir=" .. dir)
  end

  local toolchain, unknown = M.detect_toolchain(dir)
  if not toolchain then
    notify_once(
      root,
      ("clangd: unknown compiler %s in %s; clangd runs without toolchain setup."):format(
        unknown and ("`" .. unknown .. "`") or "(none listed)",
        dir
      )
    )
    return cmd, nil
  end
  if toolchain.kind == "gnu" then
    table.insert(cmd, "--query-driver=" .. toolchain.compiler)
    return cmd, nil
  end
  cmd[1] = M.msvc_clangd(toolchain.compiler) or cmd[1]
  return cmd, M.vcvars_env(M.vcvars_arch(toolchain.compiler))
end

--- The project root for the current buffer: its clangd client's root, else the nearest root marker, else the cwd.
---@return string
local function current_root()
  local client = vim.lsp.get_clients({ bufnr = 0, name = "clangd" })[1]
  if client and client.root_dir then
    return client.root_dir
  end
  return vim.fs.root(0, { ".clangd", "compile_commands.json", "CMakePresets.json", ".git" }) or vim.fn.getcwd()
end

--- Restarts clangd for a root, so a newly saved database folder applies now. vim.lsp.enable starts clangd again on
--- the FileType event, so this stops the client and fires FileType again in the buffers it served.
---@param root string
local function restart(root)
  for _, client in ipairs(vim.lsp.get_clients { name = "clangd" }) do
    if client.root_dir and store_key(client.root_dir) == store_key(root) then
      local buffers = vim.tbl_keys(client.attached_buffers)
      client:stop()
      vim.defer_fn(function()
        for _, buf in ipairs(buffers) do
          if vim.api.nvim_buf_is_valid(buf) then
            vim.api.nvim_exec_autocmds("FileType", { buffer = buf })
          end
        end
      end, 500)
    end
  end
end

--- Saves `dir` as the database folder for the current project and restarts clangd for it.
---@param dir string
local function choose(dir)
  local root = current_root()
  local ok, err = M.save(root, dir)
  if not ok then
    vim.notify("clangd: " .. err, vim.log.levels.ERROR)
    return
  end
  vim.notify(("clangd: using %s for %s"):format(M.saved(root), root))
  restart(root)
end

--- :ClangdDatabase [folder] and <leader>cD: choose the compile_commands.json folder for the current project.
--- Without a folder, prompts with folder completion, starting at the project root.
function M.setup()
  vim.api.nvim_create_user_command("ClangdDatabase", function(opts)
    if opts.args ~= "" then
      return choose(opts.args)
    end
    vim.ui.input(
      { prompt = "compile_commands.json folder: ", default = current_root() .. "/", completion = "dir" },
      function(input)
        if input and input ~= "" then
          choose(input)
        end
      end
    )
  end, { nargs = "?", complete = "dir", desc = "Choose the compile_commands.json folder for this project" })

  vim.keymap.set(
    "n",
    "<leader>cD",
    "<CMD>ClangdDatabase<CR>",
    { desc = "Choose clangd's compile_commands.json folder" }
  )
end

return M
