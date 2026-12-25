-- blink.cmp's options (lua/plugins/coding/blink.lua passes them to setup), and its Rust matcher built in the
-- background so the build never freezes Neovim.

---@module "blink.cmp"

---@class utils.blink
local M = {}

---@type blink.cmp.AppearanceConfigPartial
M.appearance = {
  kind_icons = Utils.ui.icons.kinds.lsp,
}

---@type blink.cmp.KeymapConfig
M.keymap = { preset = "default" }

---@type blink.cmp.CmdlineConfigPartial
M.cmdline = {
  enabled = true,
  -- v2 treats `cmdline` as a whole config for cmdline mode, so `sources` has the top-level shape: a table whose
  -- `default` may be a function. v2's reference.md still shows a bare function here, which its validator rejects.
  sources = {
    default = function()
      local type = vim.fn.getcmdtype()
      if type == "/" or type == "?" then
        return { "buffer" }
      end
      if type == ":" or type == "@" then
        return { "cmdline", "path" }
      end
      return {}
    end,
  },
  completion = {
    menu = { auto_show = true },
    ghost_text = { enabled = false },
  },
}

---@type blink.cmp.CompletionConfigPartial
M.completion = {
  accept = {
    auto_brackets = { enabled = false },
  },
  documentation = {
    auto_show = false,
    auto_show_delay_ms = 200,
    treesitter_highlighting = true,
  },
  menu = {
    scrollbar = false,
    draw = {
      treesitter = { "lsp" },
      padding = { 1, 1 },
      columns = { { "kind_icon", gap = 1 }, { "label", "kind", gap = 1 }, { "source_name" } },
      components = {
        source_name = {
          width = { max = 30 },
          -- The language server's name rather than "LSP", so two servers on one file can be told apart.
          text = function(ctx)
            return ctx.item.client_name or ctx.source_name
          end,
          highlight = "BlinkCmpSource",
        },
      },
    },
  },
  ghost_text = { enabled = false },
  list = {
    selection = {
      auto_insert = function(ctx)
        return ctx.mode ~= "cmdline"
      end,
      preselect = function(ctx)
        return ctx.mode ~= "cmdline"
      end,
    },
  },
}

---@type blink.cmp.SignatureConfigPartial
M.signature = {
  enabled = true,
  window = {
    show_documentation = false,
  },
}

---@type blink.cmp.SourceConfigPartial
---@diagnostic disable: missing-fields
M.sources = {
  -- easy-dotnet completes NuGet packages and versions in project files, so it is listed only there: blink loads every
  -- listed source's module before asking whether it's enabled, and loading easy-dotnet's would load easy-dotnet,
  -- nvim-dap and nvim-dap-view (lua/plugins/lsp/easy-dotnet.lua keeps them out of other folders).
  default = function()
    local ext = vim.fn.expand("%:e"):lower()
    if ext == "csproj" or ext == "fsproj" then
      return { "lsp", "easy-dotnet", "path", "snippets", "buffer" }
    end
    return { "lsp", "path", "snippets", "buffer" }
  end,
  per_filetype = {
    lua = { inherit_defaults = true, "lazydev" },
    -- overseer's task form: its argument values (presets, branches), as overseer itself configures for nvim-cmp.
    OverseerForm = { "overseer", "path" },
  },
  providers = {
    overseer = {
      name = "overseer",
      module = "blink.compat.source",
    },
    ["easy-dotnet"] = {
      name = "easy-dotnet",
      enabled = true,
      module = "easy-dotnet.completion.blink",
      score_offset = 10000,
      async = true,
    },
    lazydev = {
      name = "LazyDev",
      module = "lazydev.integrations.blink",
      -- make lazydev completions top priority (see `:h blink.cmp`)
      score_offset = 100,
    },
    buffer = {
      opts = {
        -- Retrieve buffer completion from only NORMAL buffer types
        get_bufnrs = function()
          return vim.tbl_filter(function(bufnr)
            return vim.bo[bufnr].buftype == ""
          end, vim.api.nvim_list_bufs())
        end,
      },
    },
    path = {
      opts = {
        ignore_root_slash = true,
        get_cwd = function(context)
          -- a quoted "/..." in a project with a static folder
          local before = context.line:sub(1, context.cursor[2])
          if before:match([=[["']/[^"']*$]=]) then
            local root = vim.fs.root(context.bufnr, "static")
            return root and (root .. "/static") or ""
          end
          return vim.fn.getcwd()
        end,
      },
    },
  },
}

--- Switches the running blink to the Rust matcher, once the library for blink's current commit is built. Uses
--- blink.cmp.fuzzy, internal to blink, so a failure (say a blink update renames it) becomes a notification rather than
--- an error: blink's own setup picks the Rust matcher on the next start anyway.
---@return boolean switched
function M.use_rust()
  local ok, result = pcall(function()
    local fuzzy = require("blink.cmp.fuzzy")
    if fuzzy.implementation_type == "rust" then
      return false
    end
    -- Load the library first: set_implementation sets the type before it loads the module, so a failed load there
    -- would leave blink believing it runs Rust with the Lua matcher in place.
    require("blink.cmp.fuzzy.rust")
    fuzzy.set_implementation("rust")
    -- The frecency database counts as set up once the Lua matcher's no-op setup ran; the Rust one needs its own.
    fuzzy.has_init_db = false
    return true
  end)
  if not ok then
    vim.notify(
      "blink.cmp: built the Rust matcher but couldn't switch to it, restart to use it:\n" .. tostring(result),
      vim.log.levels.WARN
    )
    return false
  end
  if result then
    vim.notify("blink.cmp: switched to the Rust matcher", vim.log.levels.INFO)
  end
  return result
end

--- blink.cmp's build hook. cargo takes 3-5 minutes, and waiting for it (the build's :pwait()) froze Neovim that long, so
--- the build runs in the background: blink keeps the Lua matcher meanwhile and switches when the build is done. A
--- session already on the Rust matcher (an update) can't load a second library for the same module, so it is told a
--- restart is needed instead. blink reports the build's own progress and errors.
function M.build()
  local ok, fuzzy = pcall(require, "blink.cmp.fuzzy")
  local on_rust = ok and fuzzy.implementation_type == "rust"
  if on_rust then
    vim.notify(
      "blink.cmp: a Rust library is already built; a restart will be required once the new build is finished",
      vim.log.levels.INFO
    )
  end
  require("blink.cmp").build():on_resolve(function()
    if not on_rust then
      vim.schedule(M.use_rust)
    end
  end)
end

return M
