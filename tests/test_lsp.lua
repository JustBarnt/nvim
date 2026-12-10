local H = dofile("tests/helpers.lua")

local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local tools = dofile("lua/user/lsp.lua")
local lsp_names = vim.tbl_map(
  function(t)
    return t.lsp
  end,
  vim.tbl_filter(function(t)
    return t.lsp ~= nil
  end, tools)
)

local T = MiniTest.new_set {
  hooks = {
    pre_once = function()
      H.start(child)
    end,
    post_once = child.stop,
  },
}

-- The check that would have caught main's after/lsp/json_lsp.lua, which no enabled server matched.
T["every after/lsp file matches a server in lua/user/lsp.lua"] = function()
  local unmatched = {}
  for name, kind in vim.fs.dir("after/lsp") do
    local server = name:gsub("%.lua$", "")
    if kind == "file" and not vim.list_contains(lsp_names, server) then
      table.insert(unmatched, name)
    end
  end
  eq(unmatched, {})
end

T["every server in lua/user/lsp.lua resolves to a config with a cmd"] = function()
  H.start(child)
  local missing = child.lua_get(
    [[vim.tbl_filter(function(name) return (vim.lsp.config[name] or {}).cmd == nil end, ...)]],
    { lsp_names }
  )
  eq(missing, {})
end

-- The schemas the config passes to jsonls, as its before_init adds them when the server starts.
local jsonls_schemas = [[(function()
  local config = vim.deepcopy(vim.lsp.config.jsonls)
  config.before_init({}, config)
  return config.settings.json.schemas
end)()]]

T["jsonls gets SchemaStore's schemas when it starts, not at startup"] = function()
  H.start(child)
  eq(child.lua_get("vim.lsp.config.jsonls.settings.json.schemas == nil"), true)
  eq(child.lua_get("package.loaded['schemastore'] == nil"), true)
  eq(child.lua_get("#" .. jsonls_schemas .. " > 0"), true)
end

T["vsneo enables none of the LSP plugins"] = function()
  H.start(child, { vsneo = true })
  local enabled = child.lua_get([[
    vim.tbl_map(function(p) return p.name end, vim.tbl_filter(function(p)
      return p._.cond ~= false
    end, require("lazy").plugins()))
  ]])
  for _, name in ipairs { "nvim-lspconfig", "mason.nvim", "blink.cmp", "rustaceanvim", "easy-dotnet.nvim" } do
    eq(vim.list_contains(enabled, name), false)
  end
  eq(child.lua_get([[pcall(vim.api.nvim_get_autocmds, { group = "barnt/lsp_attach" })]]), false)
end

T["rust keys"] = MiniTest.new_set {
  parametrize = { { "rust-analyzer" }, { "lua_ls" } },
}

T["rust keys"]["only for rust-analyzer, and <leader>rw stays replace-word"] = function(client_name)
  H.start(child)
  child.lua("Utils.lsp.set_keymaps(0, ...)", { client_name })
  local rust_key = child.lua_get([[vim.fn.maparg("<leader>Rr", "n", false, true).buffer]])
  eq(rust_key == 1, client_name == "rust-analyzer")
  eq(
    child.lua_get([[vim.fn.maparg("<leader>rw", "n", false, true).desc]]),
    "Replace `<cword>` or visual selection in buffer"
  )
end

-- blink v2 validates its whole config (through blink.lib) and fails setup on any unknown or mistyped option. Tracking
-- main, an update can start rejecting options that worked; this catches it in checks instead of at startup.
T["blink.cmp accepts the config"] = function()
  H.start(child)
  child.lua([[require("lazy").load { plugins = { "blink.cmp" } }]])
  eq(child.lua_get("vim.v.errmsg"), "")
  eq(child.cmd_capture("messages"), "")
end

T["wants_install"] = function()
  local lsp = dofile("lua/utils/lsp.lua")
  local clangd = { lsp = "clangd", mason = "clangd", only_if_missing = "clangd" }
  eq(lsp.wants_install(clangd, false, true), false) -- a system clangd wins
  eq(lsp.wants_install(clangd, false, false), true) -- none on PATH: install
  eq(lsp.wants_install(clangd, true, false), false) -- already installed
  eq(lsp.wants_install({ lsp = "nushell" }, false, false), false) -- comes from elsewhere
  eq(lsp.wants_install({ mason = "stylua" }, false, false), true)
end

T[":LspInfo"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
  },
}

-- An in-process server: a cmd function returning the RPC table vim.lsp.start accepts. It answers initialize with a
-- serverInfo, like clangd's "clangd version ...", and records itself as clangd's cmd function does.
local fake_server = [[
  local root = ...
  local long = string.rep("C:\\include;", 30)
  local client_id = vim.lsp.start({
    name = "fake",
    root_dir = root,
    cmd = function(dispatchers)
      Utils.lsp.record("fake", root, { vim.v.progpath, "--fake-flag" }, { VCToolsVersion = "14.51.36231", INCLUDE = long })
      return {
        request = function(method, _, callback)
          vim.schedule(function()
            if method == "initialize" then
              callback(nil, { capabilities = {}, serverInfo = { name = "fake-server", version = "fake-server version 1.2" } })
            else
              callback(nil, nil)
            end
          end)
          return true, 1
        end,
        notify = function() return true end,
        is_closing = function() return false end,
        terminate = function() end,
      }
    end,
  })
  vim.wait(2000, function() return vim.lsp.get_client_by_id(client_id).initialized end)
  return Utils.lsp.info_lines(false)
]]

T[":LspInfo"]["shows the server, the recorded executable and environment"] = function()
  child.cmd("enew")
  child.api.nvim_buf_set_name(0, "Xlspinfo.cpp")
  local lines = child.lua(fake_server, { H.root })
  local text = table.concat(lines, "\n")
  local function has(s)
    eq(text:find(s, 1, true) ~= nil, true, s)
  end
  has("## fake (id ")
  has("running)")
  -- The version starts with the name, as clangd's does ("clangd version 23.1.0"); the name isn't shown twice.
  has("- Server: fake-server version 1.2\n")
  has("- Executable: `" .. vim.fs.normalize(child.lua_get("vim.v.progpath")) .. "`")
  has("- Arguments: `--fake-flag`")
  has("  - `VCToolsVersion=14.51.36231`")
  -- INCLUDE is cut to one readable line.
  has("  - `INCLUDE=" .. string.rep("C:\\include;", 30):sub(1, 120) .. "…`")
  has("- Root: `" .. H.root .. "`")
  has("- Buffers: Xlspinfo.cpp")
  has("- Offset encoding: utf-16")
end

T[":LspInfo"]["a mason .cmd shim leads to the exe it runs"] = function()
  local dir = vim.fs.normalize(vim.fn.tempname())
  local exe = vim.fs.joinpath(dir, "packages/clangd/clangd_23.1.0/bin/clangd.exe")
  vim.fn.mkdir(vim.fs.dirname(exe), "p")
  vim.fn.writefile({}, exe)
  vim.fn.mkdir(vim.fs.joinpath(dir, "bin"), "p")
  local shim = vim.fs.joinpath(dir, "bin/clangd.CMD")
  -- The last line of mason's shim.
  vim.fn.writefile({
    "@ECHO off",
    [[endLocal & goto #_undefined_# 2>NUL || title %COMSPEC% & "%dp0%\..\packages\clangd\clangd_23.1.0\bin\clangd.exe" %*]],
  }, shim)
  local target = child.lua_get("Utils.lsp.shim_target(...)", { shim })
  local not_shim = child.lua_get("Utils.lsp.shim_target(...)", { exe })
  vim.fn.delete(dir, "rf")
  eq(target:lower(), exe:lower())
  eq(not_shim, vim.NIL)
end

T[":LspInfo"]["a table cmd is shown with its PATH lookup"] = function()
  local started = child.lua_get([[Utils.lsp.started_by({ name = "x", config = { cmd = { "nvim", "--stdio" } } })]])
  eq(started.cmd, { "nvim", "--stdio" })
  eq(child.lua_get([[Utils.lsp.started_by({ name = "x", config = { cmd = function() end } })]]), vim.NIL)
end

T[":LspInfo"]["no clients, and the command opens a float that q closes"] = function()
  eq(
    child.lua_get("Utils.lsp.info_lines(false)")[5],
    "No LSP clients are attached to this buffer. `:LspInfo!` lists all."
  )
  -- Ours, not lspconfig's alias for :checkhealth vim.lsp.
  child.lua([[require("lazy").load { plugins = { "nvim-lspconfig" } }]])
  eq(child.lua_get("vim.api.nvim_get_commands({}).LspInfo.desc"):find("executable", 1, true) ~= nil, true)
  local wins = #child.api.nvim_list_wins()
  child.cmd("LspInfo!")
  eq(#child.api.nvim_list_wins(), wins + 1)
  eq(child.bo.filetype, "markdown")
  child.type_keys("q")
  eq(#child.api.nvim_list_wins(), wins)
end

T[":LspRestart"] = MiniTest.new_set {
  hooks = {
    pre_case = function()
      H.start(child)
    end,
  },
}

-- An enabled config for a made-up filetype whose in-process server exits on `exit`, as a real one does, and counts its
-- starts: a fresh start runs the cmd again.
local restartable = [[
  _G.starts = 0
  vim.lsp.config("fakerestart", {
    filetypes = { "fakeft" },
    root_dir = function(_, on_dir) on_dir(vim.fn.getcwd()) end,
    cmd = function(dispatchers)
      _G.starts = _G.starts + 1
      local closing = false
      return {
        request = function(method, _, callback)
          vim.schedule(function() callback(nil, method == "initialize" and { capabilities = {} } or nil) end)
          return true, 1
        end,
        notify = function(method)
          if method == "exit" then
            closing = true
            vim.schedule(function() dispatchers.on_exit(0, 0) end)
          end
          return true
        end,
        is_closing = function() return closing end,
        terminate = function() closing = true end,
      }
    end,
  })
  vim.lsp.enable("fakerestart")
  local function client() return vim.lsp.get_clients({ name = "fakerestart" })[1] end
  vim.cmd.enew()
  vim.bo.filetype = "fakeft"
  _G.first_buf = vim.api.nvim_get_current_buf()
  vim.cmd.new()
  vim.bo.filetype = "fakeft"
  vim.wait(2000, function() return client() and client().initialized end)
  return client().id
]]

T[":LspRestart"]["a new client, started fresh, in every buffer the old one served"] = function()
  local old = child.lua(restartable)
  child.cmd("LspRestart")
  local result = child.lua(
    [[
    local old = ...
    local function client() return vim.lsp.get_clients({ name = "fakerestart" })[1] end
    vim.wait(5000, function() return client() and client().id ~= old and client().initialized end)
    local new, gone = client(), vim.lsp.get_client_by_id(old)
    return {
      starts = _G.starts,
      new_id = new.id ~= old,
      old_stopped = gone == nil or gone:is_stopped(),
      -- attached_buffers holds each buffer's language id.
      buffers = { new.attached_buffers[_G.first_buf] ~= nil, new.attached_buffers[vim.api.nvim_get_current_buf()] ~= nil },
      clients = #vim.lsp.get_clients({ name = "fakerestart" }),
    }
  ]],
    { old }
  )
  eq(result, { starts = 2, new_id = true, old_stopped = true, buffers = { true, true }, clients = 1 })
end

T[":LspRestart"]["a name the buffer has no client for: says so, stops nothing"] = function()
  local old = child.lua(restartable)
  child.lua([[_G.notes = {}; vim.notify = function(msg) table.insert(_G.notes, msg) end]])
  child.cmd("LspRestart clangd")
  eq(child.lua_get("_G.notes"), { "LspRestart: no clangd client attached to this buffer" })
  eq(child.lua_get("vim.lsp.get_clients({ name = 'fakerestart' })[1].id"), old)
  eq(child.lua_get("_G.starts"), 1)
end

T[":LspRestart"]["on <leader>cR, with the buffer's client names to complete"] = function()
  child.lua(restartable)
  eq(child.lua_get([[vim.fn.maparg(" cR", "n", false, true).desc]]), "Restart LSP")
  eq(child.lua_get([[vim.fn.getcompletion("LspRestart ", "cmdline")]]), { "fakerestart" })
end

T["jsonls: every schema's fileMatch is a list; the DSC schema only for *.dsc.json"] = function()
  -- A bare string bound the DSC schema to every JSON file, so a plain file's own keys were never offered.
  local schemas = child.lua_get([[(function(schemas)
    local out = {}
    for _, s in ipairs(schemas) do
      -- No fileMatch is fine (a schema used only through a file's $schema); a string is the bug.
      if s.name == "*.dsc.json" or s.name == "CMakePresets.json" or type(s.fileMatch) == "string" then
        table.insert(out, { name = s.name, fileMatch = s.fileMatch })
      end
    end
    return out
  end)(]] .. jsonls_schemas .. [[)]])
  eq(schemas, {
    { name = "CMakePresets.json", fileMatch = { "CMakePresets.json", "CMakeUserPresets.json" } },
    { name = "*.dsc.json", fileMatch = { "*.dsc.json" } },
  })
end

return T
