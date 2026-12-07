-- qmlls for QML: Waku shells (Brent's Waku, a Windows shell with a Quickshell-compatible QML API), later Qt apps.
-- Qt's types complete only with the qmlls of a Qt installation, which finds that Qt's QML modules by itself; Mason's
-- qmlls is a standalone build with none behind it (tested: QtQuick types missing, as with `--bare`). Waku's types need
-- Waku's build folder of modules as an import path (its docs/building.md: "for an editor, pass it to qmlls").

---@class utils.qml
local M = {}

-- Where the Qt installer puts Qt when QTDIR isn't set: <root>\<version>\<kit>, e.g. C:\Qt\6.12.0\msvc2022_64.
M.qt_root = "C:/Qt"

--- True for an existing folder. Takes nil, so an unset variable (vim.env.QTDIR) can be passed straight in.
---@param path string?
---@return boolean
local function is_dir(path)
  local stat = path and vim.uv.fs_stat(path)
  return stat ~= nil and stat.type == "directory"
end

--- "6.12.0" -> { 6, 12, 0 }: compared numerically, so 6.12 is newer than 6.9.
---@param version string
---@return integer[]
local function parts(version)
  local out = {}
  for n in version:gmatch("%d+") do
    table.insert(out, tonumber(n))
  end
  return out
end

--- Compares part by part, a missing part counting as 0, so 6.12 is newer than 6.9 and 6.12 equals 6.12.0.
---@param a string
---@param b string
---@return boolean a is newer than b
local function newer(a, b)
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    if (pa[i] or 0) ~= (pb[i] or 0) then
      return (pa[i] or 0) > (pb[i] or 0)
    end
  end
  return false
end

--- The Qt kit folder (C:\Qt\6.12.0\msvc2022_64): QTDIR when set (the variable Qt's tools and Qt VS Tools use), else the
--- newest version's MSVC 64-bit kit under qt_root.
---@return string?
function M.qt_dir()
  if is_dir(vim.env.QTDIR) then
    return vim.fs.normalize(vim.env.QTDIR)
  end
  local best_version, best_kit
  for version, kind in vim.fs.dir(M.qt_root) do
    if kind == "directory" and version:match("^%d+%.%d+") and (not best_version or newer(version, best_version)) then
      for kit, kit_kind in vim.fs.dir(vim.fs.joinpath(M.qt_root, version)) do
        if kit_kind == "directory" and kit:match("^msvc.*_64$") then
          best_version, best_kit = version, kit
        end
      end
    end
  end
  return best_version and vim.fs.joinpath(M.qt_root, best_version, best_kit) or nil
end

--- Qt's documentation for the kit, for hover: the installer puts it in <root>\Docs\Qt-<version>.
---@param qt_dir string
---@return string?
local function docs_dir(qt_dir)
  local version_dir = vim.fs.dirname(qt_dir)
  local docs = vim.fs.joinpath(vim.fs.dirname(version_dir), "Docs", "Qt-" .. vim.fs.basename(version_dir))
  return is_dir(docs) and docs or nil
end

--- Waku's config home, as Waku finds it: WAKU_CONFIG_HOME, else %USERPROFILE%\.config\waku.
---@return string
local function waku_config_home()
  return vim.env.WAKU_CONFIG_HOME or vim.fs.joinpath(vim.env.USERPROFILE or vim.env.HOME or "~", ".config", "waku")
end

-- Messages already shown this session, by kind: each problem is said once, not on every qmlls start.
local warned = {}

--- Shows `msg` once per session for `key`, not on every qmlls start.
---@param key string
---@param msg string
local function warn(key, msg)
  if not warned[key] then
    warned[key] = true
    vim.notify("qmlls: " .. msg, vim.log.levels.WARN)
  end
end

--- Forgets the messages shown, so they can come again (tests).
function M.reset_warnings()
  warned = {}
end

--- Checks WAKU_QML_MODULES when it is set: the folder exists, and its waku module has the .qmltypes that a Waku build
--- writes. A configured but unbuilt build folder has the qmldir files without them, and qmlls then knows none of
--- Waku's C++ types (ShellRoot, PanelWindow...).
---@param dir string
local function check_waku_modules(dir)
  if not is_dir(dir) then
    warn("waku-missing", ("WAKU_QML_MODULES is %s, which doesn't exist"):format(dir))
    return
  end
  local qmldir = io.open(vim.fs.joinpath(dir, "waku", "qmldir"), "r")
  if not qmldir then
    warn(
      "waku-no-module",
      ("WAKU_QML_MODULES (%s) has no waku module: point it at Waku's build\\<preset>\\qml_modules"):format(dir)
    )
    return
  end
  local typeinfo = qmldir:read("*a"):match("\ntypeinfo%s+(%S+)")
  qmldir:close()
  if typeinfo and not vim.uv.fs_stat(vim.fs.joinpath(dir, "waku", typeinfo)) then
    warn(
      "waku-unbuilt",
      ("%s has no type files yet: build Waku once (cmake --build --preset <preset> --target all_qmltyperegistrations)"):format(
        dir
      )
    )
  end
end

--- on_attach for qmlls: a file that imports Waku's modules while WAKU_QML_MODULES isn't set.
---@param buf integer
function M.check_buffer(buf)
  if vim.env.WAKU_QML_MODULES and vim.env.WAKU_QML_MODULES ~= "" then
    return
  end
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 200, false)) do
    if line:match("^%s*import%s+waku") or line:match("^%s*import%s+Quickshell") then
      warn(
        "waku-unset",
        "this file imports Waku's modules, but WAKU_QML_MODULES isn't set (Waku's build\\<preset>\\qml_modules)"
      )
      return
    end
  end
end

--- The qmlls command for a project. Each import path only when its folder exists:
--- - WAKU_QML_MODULES, set per machine to Waku's build\<preset>\qml_modules (waku, waku.widgets, Quickshell.*);
--- - <root>\modules: the project is a Waku config home (the folder with shell.qml, see after/lsp/qmlls.lua), and Waku
---   imports its modules folder (D:\waku-octalia\modules holds qs.Commons, qs.Widgets...);
--- - the default config home's modules, for a QML file outside any config home.
--- --no-cmake-calls: qmlls otherwise starts CMake builds of a project in the background while you edit.
---@param root? string
---@return string[]
function M.cmd(root)
  local qt = M.qt_dir()
  local exe = qt and vim.fs.joinpath(qt, "bin", "qmlls.exe")
  local cmd = { exe and vim.uv.fs_stat(exe) and exe or "qmlls", "--no-cmake-calls" }
  if cmd[1] == "qmlls" then
    warn(
      "no-qt",
      vim.fn.executable("qmlls") == 1
          and "no Qt found (QTDIR, or a kit in " .. M.qt_root .. "): using qmlls from PATH, which may not know Qt's types"
        or "no Qt found: set QTDIR to a Qt kit (e.g. C:\\Qt\\6.12.0\\msvc2022_64)"
    )
  end
  if vim.env.WAKU_QML_MODULES and vim.env.WAKU_QML_MODULES ~= "" then
    check_waku_modules(vim.fs.normalize(vim.env.WAKU_QML_MODULES))
  end
  local seen = {}
  local candidates = {
    vim.env.WAKU_QML_MODULES,
    root and vim.fs.joinpath(root, "modules"),
    vim.fs.joinpath(waku_config_home(), "modules"),
  }
  for i = 1, 3 do
    local dir = candidates[i]
    local normalized = dir and vim.fs.normalize(dir)
    if is_dir(normalized) and not seen[normalized:lower()] then
      seen[normalized:lower()] = true
      vim.list_extend(cmd, { "-I", normalized })
    end
  end
  local docs = qt and docs_dir(qt)
  if docs then
    vim.list_extend(cmd, { "-d", docs })
  end
  return cmd
end

return M
