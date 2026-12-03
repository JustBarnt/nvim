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
  default = { "lsp", "easy-dotnet", "path", "snippets", "buffer" },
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
        get_cwd = function(_)
          return vim.fn.getcwd()
        end,
      },
    },
  },
}

return M
