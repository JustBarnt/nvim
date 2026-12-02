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

T["jsonls gets SchemaStore's schemas"] = function()
  H.start(child)
  eq(child.lua_get("#vim.lsp.config.jsonls.settings.json.schemas > 0"), true)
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

return T
