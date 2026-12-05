-- qmlls's command (lua/utils/qml.lua): which Qt, which import paths, which docs. A fake Qt folder stands in for C:\Qt.
local H = dofile("tests/helpers.lua")
local qml = require("utils.qml")

local eq = MiniTest.expect.equality

local root, saved_root, saved_notify
local saved_env = {}
local notes = {}
local ENV = { "QTDIR", "WAKU_QML_MODULES", "WAKU_CONFIG_HOME" }

---@param path string
local function touch(path)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile({}, path)
end

local T = MiniTest.new_set {
  hooks = {
    pre_case = function()
      root = vim.fs.normalize(vim.fn.tempname())
      saved_root = qml.qt_root
      qml.qt_root = root .. "/Qt"
      for _, name in ipairs(ENV) do
        saved_env[name] = vim.env[name]
        vim.env[name] = nil
      end
      -- No user plugins folder unless a case makes one.
      vim.env.WAKU_CONFIG_HOME = root .. "/waku-config"
      notes = {}
      saved_notify = vim.notify
      vim.notify = function(msg)
        table.insert(notes, msg)
      end
      qml.reset_warnings()
    end,
    post_case = function()
      vim.notify = saved_notify
      qml.qt_root = saved_root
      for _, name in ipairs(ENV) do
        vim.env[name] = saved_env[name]
      end
      vim.fn.delete(root, "rf")
    end,
  },
}

T["the newest MSVC kit, by version number, with its docs"] = function()
  -- As text, 6.9.1 would sort last; a MinGW kit is skipped.
  for _, kit in ipairs { "6.9.1/msvc2022_64", "6.10.2/msvc2019_64", "6.12.0/msvc2022_64", "6.12.0/mingw_64" } do
    touch(root .. "/Qt/" .. kit .. "/bin/qmlls.exe")
  end
  vim.fn.mkdir(root .. "/Qt/Docs/Qt-6.12.0", "p")
  eq(qml.cmd(), {
    root .. "/Qt/6.12.0/msvc2022_64/bin/qmlls.exe",
    "--no-cmake-calls",
    "-d",
    root .. "/Qt/Docs/Qt-6.12.0",
  })
end

T["QTDIR wins over the newest in the Qt folder"] = function()
  touch(root .. "/Qt/6.12.0/msvc2022_64/bin/qmlls.exe")
  touch(root .. "/Other/6.8.0/msvc2022_64/bin/qmlls.exe")
  vim.env.QTDIR = root .. "/Other/6.8.0/msvc2022_64"
  eq(qml.cmd()[1], root .. "/Other/6.8.0/msvc2022_64/bin/qmlls.exe")
end

T["Waku's modules and the config home's modules, each only when it exists"] = function()
  touch(root .. "/Qt/6.12.0/msvc2022_64/bin/qmlls.exe")
  vim.env.WAKU_QML_MODULES = root .. "/waku/build/x64-release/qml_modules"
  eq(vim.list_contains(qml.cmd(), "-I"), false)
  vim.fn.mkdir(root .. "/waku/build/x64-release/qml_modules", "p")
  vim.fn.mkdir(root .. "/waku-config/modules", "p")
  eq(vim.list_slice(qml.cmd(), 3), {
    "-I",
    root .. "/waku/build/x64-release/qml_modules",
    "-I",
    root .. "/waku-config/modules",
  })
end

T["a config home's own modules folder, as Waku imports it"] = function()
  -- Like D:\waku-octalia: shell.qml and modules\qs\... in a config home that isn't the default one.
  touch(root .. "/octalia/shell.qml")
  vim.fn.mkdir(root .. "/octalia/modules/qs/Commons", "p")
  eq(qml.cmd(root .. "/octalia"), { "qmlls", "--no-cmake-calls", "-I", root .. "/octalia/modules" })
  -- The same folder twice (the root is also the default config home) goes in once.
  vim.env.WAKU_CONFIG_HOME = root .. "/octalia"
  eq(qml.cmd(root .. "/octalia"), { "qmlls", "--no-cmake-calls", "-I", root .. "/octalia/modules" })
end

T["without any Qt, a qmlls on PATH"] = function()
  eq(qml.cmd(), { "qmlls", "--no-cmake-calls" })
end

T["warnings"] = MiniTest.new_set()

T["warnings"]["none when Qt and Waku's built modules are there"] = function()
  touch(root .. "/Qt/6.12.0/msvc2022_64/bin/qmlls.exe")
  vim.fn.mkdir(root .. "/mods/waku", "p")
  vim.fn.writefile({ "module waku", "typeinfo waku_host.qmltypes" }, root .. "/mods/waku/qmldir")
  touch(root .. "/mods/waku/waku_host.qmltypes")
  vim.env.WAKU_QML_MODULES = root .. "/mods"
  qml.cmd()
  eq(notes, {})
end

T["warnings"]["no Qt: once, however often qmlls starts"] = function()
  qml.cmd()
  qml.cmd()
  eq(#notes, 1)
  eq(notes[1]:find("no Qt found", 1, true) ~= nil, true)
end

T["warnings"]["WAKU_QML_MODULES pointing nowhere"] = function()
  touch(root .. "/Qt/6.12.0/msvc2022_64/bin/qmlls.exe")
  vim.env.WAKU_QML_MODULES = root .. "/nowhere"
  qml.cmd()
  eq(#notes, 1)
  eq(notes[1]:find("doesn't exist", 1, true) ~= nil, true)
end

T["warnings"]["an unbuilt Waku build folder: qmldir without its type file"] = function()
  touch(root .. "/Qt/6.12.0/msvc2022_64/bin/qmlls.exe")
  vim.fn.mkdir(root .. "/mods/waku", "p")
  vim.fn.writefile({ "module waku", "typeinfo waku_host.qmltypes" }, root .. "/mods/waku/qmldir")
  vim.env.WAKU_QML_MODULES = root .. "/mods"
  qml.cmd()
  eq(#notes, 1)
  eq(notes[1]:find("all_qmltyperegistrations", 1, true) ~= nil, true)
end

T["warnings"]["a file importing waku without WAKU_QML_MODULES; not for plain Qt Quick"] = function()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "import QtQuick", "Item {}" })
  qml.check_buffer(buf)
  eq(notes, {})
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "import QtQuick", "import waku", "ShellRoot {}" })
  qml.check_buffer(buf)
  qml.check_buffer(buf)
  vim.api.nvim_buf_delete(buf, { force = true })
  eq(#notes, 1)
  eq(notes[1]:find("WAKU_QML_MODULES isn't set", 1, true) ~= nil, true)
end

T["wiring: qmlls is enabled, rooted at a config home, and qml files get the qmljs parser"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local result = child.lua([[
    local config = vim.lsp.config.qmlls
    return {
      enabled = vim.lsp.is_enabled("qmlls"),
      cmd = type(config.cmd),
      root_markers = config.root_markers,
      lang = vim.treesitter.language.get_lang("qml"),
    }
  ]])
  child.stop()
  eq(result, { enabled = true, cmd = "function", root_markers = { "shell.qml", ".git" }, lang = "qmljs" })
end

T[":LspInfo shows the command the cmd function started"] = function()
  local child = MiniTest.new_child_neovim()
  H.start(child)
  local recorded = child.lua([[
    -- Run the cmd function as a client start would, with a stand-in for the server process.
    local start = vim.lsp.rpc.start
    vim.lsp.rpc.start = function() return {} end
    vim.lsp.config.qmlls.cmd({}, { root_dir = "D:/somewhere" })
    vim.lsp.rpc.start = start
    return Utils.lsp.started_by({ name = "qmlls", root_dir = "D:/somewhere", config = {} })
  ]])
  child.stop()
  eq(recorded and recorded.cmd[2], "--no-cmake-calls")
end

return T
