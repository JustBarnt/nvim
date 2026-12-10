-- Gives clangd the right compile_commands.json and toolchain for a project, with no symlink or manual step.
-- Everything but vcvars_env and prepare only reads files, so tests run it on fixture folders without a compiler.
-- Manual test projects for every layout: D:\clangd-tests (setup.ps1 rebuilds them, README.md lists the checks).

---@class utils.clangd
local M = {}

-- clangd and the flags it always gets, before M.command adds the database and toolchain. after/lsp/clangd.lua starts
-- the editor's clangd with them, and :ClangdCheck runs clangd --check with them, so both parse a file the same way.
M.base = {
  "clangd",
  "--background-index",
  "--clang-tidy",
  "--header-insertion=never",
  "--completion-style=detailed",
  "--function-arg-placeholders=1",
}

--- A JSON file decoded, nil when it is missing or doesn't parse: a compile_commands.json clangd is still writing, or a
--- damaged store, reads as nothing found rather than an error at clangd's start.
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

--- A file's modification time in seconds, 0 when missing. Seconds are enough here: it orders build folders by when
--- they were configured, which is minutes apart, not milliseconds.
---@param path string
---@return integer
local function mtime(path)
  local stat = vim.uv.fs_stat(path)
  return stat and stat.mtime.sec or 0
end

--- Whether a folder holds a compile_commands.json. Only that it exists: reading it is left to clangd and
--- detect_toolchain, so the search over build folders stays cheap.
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

--- The database folders chosen with :ClangdDatabase, by project root (store_key). A missing or damaged file reads as
--- empty: the automatic search then decides, as before any choice.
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
  local cmake = require("utils.cmake")
  local by_name, names = cmake.presets(root, "configurePresets")
  for _, name in ipairs(names) do
    local dir = cmake.binary_dir(root, name, by_name)
    if dir and has_database(dir) and not vim.list_contains(from_presets, dir) then
      table.insert(from_presets, dir)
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
    -- CMake can write 8.3 short names (.../MSVC/1451~1.362/...), which hide the toolset version msvc_toolchain
    -- reads. fs_realpath returns the long form. Only for MSVC: --query-driver must match the database's own spelling.
    local long = vim.uv.fs_realpath(compiler)
    return { kind = "msvc", compiler = long and vim.fs.normalize(long) or compiler }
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

--- The Visual Studio install and MSVC toolset a compiler comes from, read from its path:
--- <install>/VC/Tools/MSVC/<toolset>/bin/Hostx64/x64/cl.exe. clangd's environment and clangd itself come from these,
--- so headers, libraries and clangd all match what built the project. A clang-cl from Visual Studio
--- (<install>/VC/Tools/Llvm/...) has an install and no toolset; one from a standalone LLVM has neither.
---@param compiler string cl.exe or clang-cl path, forward slashes
---@return utils.msvc.Opts
function M.msvc_toolchain(compiler)
  local install = compiler:match("^(.-)/[Vv][Cc]/[Tt]ools/")
  local toolset = compiler:match("/[Vv][Cc]/[Tt]ools/[Mm][Ss][Vv][Cc]/(%d+%.%d+[%.%d]*)/")
  return { install = install, toolset = toolset }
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
  local install = M.msvc_toolchain(compiler).install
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

-- Parses `set` output (lua/utils/msvc.lua).
M.parse_set = require("utils.msvc").parse_set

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

--- The toolchain variables of vcvarsall.bat's environment (lua/utils/msvc.lua), for running clangd against an
--- MSVC build. Uses the compiler's own install and toolset when given. If that toolset or install is gone (removed
--- since the build), it falls back to the install's newest toolset, then the newest Visual Studio, and says so.
--- `get_env` is msvc.env by default; M.prepare passes msvc.env_async, which makes this async too.
---@param arch string vcvarsall.bat argument, from vcvars_arch
---@param toolchain? utils.msvc.Opts from msvc_toolchain
---@param get_env? fun(arg: string, opts: utils.msvc.Opts): table<string, string>?
---@return table<string, string>?
function M.vcvars_env(arch, toolchain, get_env)
  get_env = get_env or require("utils.msvc").env
  toolchain = toolchain or {}
  local tries = {
    toolchain,
    { install = toolchain.install },
    {},
  }
  for i, opts in ipairs(tries) do
    -- Skip a try that is the same as the one before it (no toolset, or no install).
    local same = i > 1 and opts.install == tries[i - 1].install and opts.toolset == tries[i - 1].toolset
    if not same then
      local env = get_env(arch, opts)
      if env then
        if i > 1 then
          -- Once per message: every clangd start for this compiler takes the same fallback.
          vim.notify_once(
            ("clangd: MSVC %s from %s is not installed; using %s."):format(
              toolchain.toolset or "toolset",
              toolchain.install or "Visual Studio",
              env.VCToolsVersion or "the newest"
            ),
            vim.log.levels.WARN
          )
        end
        return M.toolchain_env(env)
      end
    end
  end
  vim.notify_once("clangd: vcvarsall.bat failed; clangd runs without the MSVC environment.", vim.log.levels.WARN)
  return nil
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

M.root_markers = { ".clangd", "compile_commands.json", "CMakePresets.json", ".git" }

-- The source files of each database folder, as store keys, kept while compile_commands.json is unchanged: M.root reads
-- them for every buffer clangd starts on, and a solution's database can be megabytes.
---@type table<string, { mtime: integer, size: integer, files: string[] }>
local database_keys_cache = {}

--- The source files of the database in `dir`, as store keys (normalized, lower case on Windows).
---@param dir string
---@return string[]
local function database_keys(dir)
  local stat = vim.uv.fs_stat(vim.fs.joinpath(dir, "compile_commands.json"))
  if not stat then
    return {}
  end
  local cached = database_keys_cache[dir]
  if cached and cached.mtime == stat.mtime.sec and cached.size == stat.size then
    return cached.files
  end
  local files = vim.tbl_map(store_key, M.database_files(dir))
  database_keys_cache[dir] = { mtime = stat.mtime.sec, size = stat.size, files = files }
  return files
end

--- The nearest root above `near` whose saved database lists a source file inside `near`, nil when none does. A library
--- with its own solution (Root/LibUtils/LibUtils.sln) inside a solution that builds it (Root/ConTCP.sln) gets the
--- library's folder as its root, but only the outer solution has a database: its files belong to the outer root.
---@param near string
---@return string?
local function covering_root(near)
  near = vim.fs.normalize(near)
  local near_key = store_key(near)
  local best ---@type string?
  for root_key, dir in pairs(read_store()) do
    local above = #root_key < #near_key and near_key:sub(1, #root_key + 1) == root_key .. "/"
    if above and (not best or #root_key > #best) and has_database(dir) then
      for _, file in ipairs(database_keys(dir)) do
        if file:sub(1, #near_key + 1) == near_key .. "/" then
          best = root_key
          break
        end
      end
    end
  end
  -- The store's key is lower case on Windows; the same length of `near` keeps the path as it is spelled.
  return best and near:sub(1, #best)
end

--- clangd's project root for a buffer or file: the nearest root marker, else the folder of a Visual Studio solution, so
--- :VcxprojDatabase's database applies to it (utils/vcxproj.lua's root() finds the same one). A root with no database
--- of its own becomes the outer root whose saved database lists files in it (covering_root), so one clangd serves the
--- whole solution, as Visual Studio does.
---@param source integer|string buffer or file path
---@return string?
function M.root(source)
  local near = vim.fs.root(source, M.root_markers)
    or vim.fs.root(source, function(name)
      return name:lower():match("%.slnx?$") ~= nil
    end)
  if not near or M.find_database(near) then
    return near
  end
  return covering_root(near) or near
end

--- The first of `candidates` (solutions or .vcxproj files) with a C++ project. A C# solution has none, and clangd has
--- nothing to say about it.
---@param candidates string[]
---@return string?
local function first_cpp(candidates)
  local vcxproj = require("utils.vcxproj")
  for _, path in ipairs(candidates) do
    if #vcxproj.projects(path) > 0 then
      return path
    end
  end
end

--- The Visual Studio solution (or .vcxproj) with C++ projects for a root: at or above it, else at or above the cwd
--- while the cwd is inside the root. A repository often keeps its solutions in a subfolder (wxWidgets' build\msw),
--- where Brent starts Neovim, and the root is the repository's.
---@param root string
---@return string?
function M.solution(root)
  local vcxproj = require("utils.vcxproj")
  local found = first_cpp(vcxproj.find(root))
  if found then
    return found
  end
  local cwd = vim.fs.normalize(vim.fn.getcwd())
  if vim.fs.relpath(root, cwd) then
    found = first_cpp(vcxproj.find(cwd))
    return found and vim.fs.relpath(root, found) and found or nil
  end
end

--- Says, once per root, that clangd has no database there and how to give it one. A .clangd CompilationDatabase
--- setting is the user's own answer; clangd reads it without help, so it gets no notice.
---@param root string
local function missing_database(root)
  if M.has_clangd_database_setting(root) then
    return
  end
  local message = ("clangd: no compile_commands.json found for %s. Run :ClangdDatabase (or <leader>cD) to choose its folder."):format(
    root
  )
  -- A Visual Studio project has no database of its own; :VcxprojDatabase writes one from it.
  local solution = M.solution(root)
  if solution then
    message = message
      .. (" Or run :VcxprojDatabase (or <leader>cV) to write one from %s."):format(vim.fs.basename(solution))
  end
  notify_once(root, message)
end

--- Whether a solution also has .NET projects (C#, VB, F#). Its C++ projects are then most likely libraries the .NET
--- side uses (C++/CLI wrappers and the native code they wrap), and Neovim is open for the .NET side.
---@param solution string a .sln, .slnx or .vcxproj
---@return boolean
local function has_dotnet(solution)
  for _, project in ipairs(require("utils.solution").projects(solution)) do
    if project.type == "csharp" or project.type == "vb" or project.type == "fsharp" then
      return true
    end
  end
  return false
end

--- The same notice for the project in `dir` without opening a file, for Neovim started with no file (`vim`) or a
--- :cd into a project. Only C/C++ projects: a Visual Studio solution, or a CMakeLists.txt at the root; a root marker
--- alone (.git) says nothing about the language. A solution with .NET projects as well gets no notice here (Brent,
--- 2026-12-08: a C# solution with C++/CLI dependencies warned at every start); clangd's own notice still comes when a
--- C/C++ file opens (M.command).
---@param dir string
function M.check_dir(dir)
  -- A file path in `dir`: vim.fs.root starts at a path's folder, so the search includes `dir` itself.
  local root = M.root(vim.fs.normalize(dir) .. "/x")
  if not root then
    return
  end
  local solution = M.solution(root)
  local cmake = vim.uv.fs_stat(vim.fs.joinpath(root, "CMakeLists.txt")) ~= nil
  if not (solution or cmake) or (solution and not cmake and has_dotnet(solution)) then
    return
  end
  if not M.find_database(root) then
    missing_database(root)
  end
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
    missing_database(root)
    return cmd, nil
  end
  if not M.has_clangd_database_setting(root) then
    table.insert(cmd, "--compile-commands-dir=" .. dir)
  end
  -- A database :VcxprojDatabase wrote, older than a project it came from.
  local changed = require("utils.vcxproj").stale(dir)
  if #changed > 0 then
    notify_once(
      root .. "#vcxproj",
      ("clangd: %s changed since the compile_commands.json was written: run :VcxprojDatabase"):format(
        table.concat(changed, ", ")
      )
    )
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
  return cmd, M.vcvars_env(M.vcvars_arch(toolchain.compiler), M.msvc_toolchain(toolchain.compiler))
end

--- The slow part of M.command for `root`, without blocking Neovim: vcvarsall.bat for an MSVC toolchain, about 2 s the
--- first time and cached after. Async: after it, M.command finds the environment cached and returns at once.
--- after/lsp/clangd.lua's root_dir waits for it before clangd starts, since its cmd can't wait without blocking.
---@async
---@param root string
function M.prepare(root)
  local dir = M.find_database(root)
  local toolchain = dir and M.detect_toolchain(dir)
  if toolchain and toolchain.kind == "msvc" then
    M.vcvars_env(
      M.vcvars_arch(toolchain.compiler),
      M.msvc_toolchain(toolchain.compiler),
      require("utils.msvc").env_async
    )
  end
end

--- The project root for the current buffer: its clangd client's root, else the nearest root marker, else the cwd.
---@return string
local function current_root()
  local client = vim.lsp.get_clients({ bufnr = 0, name = "clangd" })[1]
  if client and client.root_dir then
    return client.root_dir
  end
  return M.root(0) or vim.fn.getcwd()
end

--- Restarts clangd for a root and for the roots inside it, so a newly saved database folder applies now: an inner
--- root without a database of its own may now belong to this one (M.root). vim.lsp.enable starts clangd again on the
--- FileType event, so this stops the client and fires FileType again in the buffers it served.
---@param root string
local function restart(root)
  local key = store_key(root)
  for _, client in ipairs(vim.lsp.get_clients { name = "clangd" }) do
    local client_key = client.root_dir and store_key(client.root_dir)
    if client_key and (client_key == key or client_key:sub(1, #key + 1) == key .. "/") then
      local buffers = vim.tbl_keys(client.attached_buffers)
      client:stop()
      vim.defer_fn(function()
        for _, buf in ipairs(buffers) do
          if vim.api.nvim_buf_is_valid(buf) then
            vim.api.nvim_exec_autocmds("FileType", { buf = buf })
          end
        end
      end, 500)
    end
  end
end

--- Saves `dir` as the database folder for a project root and restarts clangd for it. Also used by :VcxprojDatabase
--- (lua/utils/vcxproj.lua) for the database it writes.
---@param root string
---@param dir string
function M.use(root, dir)
  local ok, err = M.save(root, dir)
  if not ok then
    vim.notify("clangd: " .. err, vim.log.levels.ERROR)
    return
  end
  vim.notify(("clangd: using %s for %s"):format(M.saved(root), root))
  restart(root)
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ :ClangdCheck                                            │
-- ╰─────────────────────────────────────────────────────────╯

-- Template argument lists longer than this many characters fold to <…> in the short views of a diagnostic. Shorter
-- ones say something at a glance (std::vector<int>, std::basic_string<char>); fmt's format strings spell out every
-- argument's type and run to hundreds.
M.template_fold_length = 24

--- A C++ message with its long template argument lists folded to `<…>`:
--- `fmt::basic_format_string<char, const char *, int>::basic_format_string<char[72], 0>` reads
--- `fmt::basic_format_string<…>::basic_format_string<char[72], 0>`. Only a `<` right after a name starts a list;
--- `operator<`, `operator<<`, `a << b`, `a <= b` and a `<` with no matching `>` stay as they are.
---@param text string
---@return string
function M.fold_templates(text)
  local out, i = {}, 1
  while i <= #text do
    local open = text:find("<", i, true)
    if not open then
      table.insert(out, text:sub(i))
      break
    end
    local before, after = text:sub(1, open - 1), text:sub(open + 1, open + 1)
    local close
    if before:match("[%w_]$") and not before:match("operator$") and after ~= "<" and after ~= "=" then
      local depth = 0
      for j = open, #text do
        local c = text:sub(j, j)
        if c == "<" then
          depth = depth + 1
        elseif c == ">" then
          depth = depth - 1
          if depth == 0 then
            close = j
            break
          end
        end
      end
    end
    if close and close - open - 1 > M.template_fold_length then
      table.insert(out, text:sub(i, open) .. "…>")
      i = close + 1
    elseif close then
      table.insert(out, text:sub(i, close))
      i = close + 1
    else
      table.insert(out, text:sub(i, open))
      i = open + 1
    end
  end
  return table.concat(out)
end

-- Filetypes clangd serves (after/lsp/clangd.lua), whose diagnostics fold_templates shortens.
local C_FILETYPES = { c = true, cpp = true, objc = true, objcpp = true, cuda = true }

--- tiny-inline-diagnostic's `format` (lua/plugins/ui/tiny-inline-diagnostic.lua): for a C or C++ buffer, the message
--- with long template argument lists folded, then the code and source the plugin adds itself when there is no format
--- (`format` replaces its whole text). nil elsewhere, which leaves the plugin's own text. The float (gl, ]d) keeps
--- the full message.
---@param diagnostic vim.Diagnostic
---@return string?
function M.inline_diagnostic(diagnostic)
  local buf = diagnostic.bufnr
  if not (buf and vim.api.nvim_buf_is_valid(buf) and C_FILETYPES[vim.bo[buf].filetype]) then
    return nil
  end
  local text = M.fold_templates(diagnostic.message)
  if diagnostic.code and diagnostic.code ~= vim.NIL then
    text = ("%s [%s]"):format(text, diagnostic.code)
  end
  if diagnostic.source then
    text = ("%s (%s)"):format(text, diagnostic.source)
  end
  return text
end

--- The errors in `clangd --check` output, as quickfix items for `file`. clangd prints each as
--- `E[time] [code] Line N: message`, and an error inside a header as `in included file: ...` on the #include's line,
--- as the editor shows it. Warnings aren't printed. E[ lines with no [code] are clangd's own log, not diagnostics.
--- Long template argument lists are folded (M.fold_templates), so a line of the list fits the window; the file's
--- diagnostic float has the full message.
---@param output string
---@param file string
---@return vim.quickfix.entry[]
function M.parse_check(output, file)
  local items = {}
  for line in vim.gsplit(output, "\n", { plain = true }) do
    local code, lnum, text = line:gsub("\r$", ""):match("^E%[[^%]]*%] %[([%w_]+)%] Line (%d+): (.*)$")
    if code then
      table.insert(items, {
        filename = file,
        lnum = tonumber(lnum),
        text = ("%s [%s]"):format(M.fold_templates(text), code),
        type = "E",
      })
    end
  end
  return items
end

--- The source files of a compile_commands.json, each once, in the database's order.
---@param dir string the database's folder
---@return string[]
function M.database_files(dir)
  local entries = read_json(vim.fs.joinpath(dir, "compile_commands.json"))
  local files, seen = {}, {}
  for _, entry in ipairs(type(entries) == "table" and entries or {}) do
    if type(entry) == "table" and type(entry.file) == "string" then
      local file = entry.file
      if not vim.fs.normalize(file):match("^%a:") and not file:match("^/") and type(entry.directory) == "string" then
        file = vim.fs.joinpath(entry.directory, file)
      end
      file = vim.fs.normalize(file)
      if not seen[store_key(file)] then
        seen[store_key(file)] = true
        table.insert(files, file)
      end
    end
  end
  return files
end

-- How many clangd --check processes run at once. Each parses one translation unit on about one core; leaving one
-- core free keeps the editor responsive while it runs.
M.check_jobs = math.max(1, math.min(8, #vim.uv.cpu_info() - 1))

---@type { done: integer, total: integer }?
local check_running

-- The last :ClangdCheck's seconds per file, per project root, for the next run's estimate. In the state folder, so
-- per machine: the same project checks at a different speed on another one. Wall time with M.check_jobs at once, so
-- it holds while the machine and the job count stay the same. A field so tests can point it elsewhere.
M.check_times_file = vim.fs.joinpath(vim.fn.stdpath("state"), "clangd-check-times.json")

--- A duration as the notices say it: seconds under two minutes, else whole minutes.
---@param seconds number
---@return string
function M.duration(seconds)
  if seconds < 120 then
    return ("%d s"):format(math.max(1, math.floor(seconds + 0.5)))
  end
  return ("%d min"):format(math.floor(seconds / 60 + 0.5))
end

--- The saved seconds per file, by root (store_key). A missing or damaged file reads as no runs yet.
---@return table<string, number>
local function read_check_times()
  local data = read_json(M.check_times_file)
  return type(data) == "table" and data or {}
end

-- Seconds one `clangd --check` of a file takes, for the first run's guess: about 4 at work, on a solution whose files
-- include windows.h, the STL and fmt (247 files took about 2 min, 8 at a time).
M.check_seconds_per_file = 4

--- How long checking `count` files of `root` should take, in seconds: its last run's seconds per file on this
--- machine, or before a first run a guess from M.check_seconds_per_file with M.check_jobs at once.
---@param root string
---@param count integer
---@return number seconds, boolean measured false for the first run's guess
function M.check_estimate(root, count)
  local per_file = read_check_times()[store_key(root)]
  if type(per_file) == "number" and per_file > 0 then
    return per_file * count, true
  end
  return count * M.check_seconds_per_file / M.check_jobs, false
end

--- Saves a run's seconds per file for its root, for the next run's estimate (M.check_estimate).
---@param root string
---@param per_file number seconds
local function save_check_time(root, per_file)
  local times = read_check_times()
  times[store_key(root)] = per_file
  vim.fn.mkdir(vim.fs.dirname(M.check_times_file), "p")
  vim.fn.writefile({ vim.json.encode(times) }, M.check_times_file)
end

--- Runs `clangd --check` on every file in a root's database, M.check_jobs at a time in the background, with the
--- command, flags and environment the editor's clangd gets (M.command), and puts the errors in the quickfix list.
--- clangd only diagnoses open files, so this is the way to see every file's errors without opening them all.
---@param root string
function M.check(root)
  if check_running then
    vim.notify(("ClangdCheck: already running (%d/%d)"):format(check_running.done, check_running.total))
    return
  end
  local dir = M.find_database(root)
  if not dir then
    vim.notify("ClangdCheck: no compile_commands.json for " .. root, vim.log.levels.ERROR)
    return
  end
  local files = M.database_files(dir)
  if #files == 0 then
    vim.notify("ClangdCheck: no files in " .. vim.fs.joinpath(dir, "compile_commands.json"), vim.log.levels.WARN)
    return
  end
  local cmd, env = M.command(root, M.base)
  local results, failed, next_file = {}, {}, 1
  check_running = { done = 0, total = #files }
  local started = vim.uv.hrtime()
  local start_message = ("ClangdCheck: %d files in the background, %d at a time"):format(#files, M.check_jobs)
  local estimate, measured = M.check_estimate(root, #files)
  if measured then
    start_message = start_message .. (". About %s, going by the last run"):format(M.duration(estimate))
  else
    start_message = start_message
      .. (". This takes a while: about %s, a first guess until a run here is timed"):format(M.duration(estimate))
  end
  vim.notify(start_message)

  local function finish()
    local items, with_errors = {}, 0
    for i = 1, #files do
      if results[i] and #results[i] > 0 then
        with_errors = with_errors + 1
        vim.list_extend(items, results[i])
      end
    end
    check_running = nil
    local elapsed = (vim.uv.hrtime() - started) / 1e9
    -- A run where clangd never ran says nothing about how long checking takes.
    if #failed < #files then
      save_check_time(root, elapsed / #files)
    end
    vim.fn.setqflist({}, " ", { title = "ClangdCheck " .. root, items = items })
    local summary = ("ClangdCheck: %d errors in %d of %d files (%s)"):format(
      #items,
      with_errors,
      #files,
      M.duration(elapsed)
    )
    if #failed > 0 then
      summary = summary .. ("\nclangd didn't run on %d: %s"):format(#failed, table.concat(failed, ", "))
    end
    vim.notify(summary, (#items > 0 or #failed > 0) and vim.log.levels.WARN or vim.log.levels.INFO)
    if #items > 0 then
      vim.cmd("botright copen")
    end
  end

  local function start_next()
    local i = next_file
    if i > #files then
      return
    end
    next_file = i + 1
    local file = files[i]
    local args = vim.list_extend(vim.deepcopy(cmd), { "--check=" .. file, "--check-locations=false" })
    local ok = pcall(vim.system, args, { text = true, env = env, cwd = root }, function(result)
      vim.schedule(function()
        -- Exit 0 is clean and a non-zero exit means errors were found; output with neither means clangd itself failed.
        local output = (result.stdout or "") .. (result.stderr or "")
        results[i] = M.parse_check(output, file)
        if result.code ~= 0 and #results[i] == 0 then
          table.insert(failed, vim.fs.basename(file))
        end
        check_running.done = check_running.done + 1
        if check_running.done == #files then
          finish()
        else
          start_next()
        end
      end)
    end)
    if not ok then
      results[i] = {}
      table.insert(failed, vim.fs.basename(file))
      check_running.done = check_running.done + 1
      if check_running.done == #files then
        vim.schedule(finish)
      else
        start_next()
      end
    end
  end

  for _ = 1, math.min(M.check_jobs, #files) do
    start_next()
  end
end

--- Saves `dir` as the database folder for the current project and restarts clangd for it.
---@param dir string
local function choose(dir)
  M.use(current_root(), dir)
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

  vim.api.nvim_create_user_command("ClangdCheck", function()
    M.check(current_root())
  end, { desc = "clangd's errors for every file in the database, in the quickfix list" })

  -- clangd starts only with a C/C++ buffer, so its notice would wait for one; Brent mostly starts Neovim with no file.
  vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged" }, {
    group = vim.api.nvim_create_augroup("user_clangd_database", { clear = true }),
    callback = function(ev)
      if ev.event == "DirChanged" and vim.v.event.scope ~= "global" then
        return
      end
      M.check_dir(vim.fn.getcwd())
    end,
  })
end

return M
