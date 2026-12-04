-- blink.cmp v2, from the main branch (no v2 release tag yet). The fuzzy matcher is built from source with cargo:
-- blink's prebuilt download uses curl, which antivirus blocks at work. v2 only downloads when download() is called.
-- Tests skip the build (NVIM_CONFIG_TEST) and use the Lua matcher instead.
local is_test = vim.env.NVIM_CONFIG_TEST == "1"

return {
  -- Lets blink use nvim-cmp sources: here overseer's, which completes values in its task form. overseer registers
  -- it through require("cmp"), which blink.compat provides.
  {
    "saghen/blink.compat",
    version = "2.*",
    lazy = true,
    opts = {},
  },
  {
    "saghen/blink.cmp",
    version = false,
    branch = "main",
    dependencies = { "saghen/blink.lib" },
    -- No lazy-loading event: Utils.lsp.capabilities() (lua/utils/lsp.lua) requires blink at startup for every
    -- server's capabilities, which loads it before any event could.
    build = function()
      if not is_test then
        -- In the background, switching to Rust when done (lua/utils/blink.lua). Use `gb` in :Lazy to rebuild.
        Utils.blink.build()
      end
    end,
    ---@module "blink.cmp"
    ---@type blink.cmp.Config
    opts = function()
      local blink = Utils.blink
      return {
        appearance = blink.appearance,
        fuzzy = { implementation = is_test and "lua" or "prefer_rust_with_warning" },
        keymap = blink.keymap,
        cmdline = blink.cmdline,
        completion = blink.completion,
        signature = blink.signature,
        sources = blink.sources,
      }
    end,
  },
}
