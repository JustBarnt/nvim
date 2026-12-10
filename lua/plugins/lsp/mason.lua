return {
  "mason-org/mason.nvim",
  -- Loaded at startup: mason puts its bin folder on PATH, where servers and formatters are looked up.
  lazy = false,
  build = ":MasonUpdate",
  opts = function()
    return {
      ui = {
        icons = {
          package_installed = Utils.ui.icons.misc.package.installed,
          package_pending = Utils.ui.icons.misc.dots,
          package_uninstalled = Utils.ui.icons.misc.package.uninstalled,
        },
      },
    }
  end,
  config = function(_, opts)
    require("mason").setup(opts)

    -- Tests never install: they have their own data folder and must not download.
    if vim.env.NVIM_CONFIG_TEST == "1" then
      return
    end

    local registry = require("mason-registry")

    -- Start the server for the current buffer once its package lands, instead of waiting for the next file.
    registry:on("package:install:success", function()
      vim.defer_fn(function()
        vim.api.nvim_exec_autocmds("FileType", { buf = vim.api.nvim_get_current_buf() })
      end, 100)
    end)

    registry.refresh(function()
      for _, tool in ipairs(require("user.lsp")) do
        -- Tools with no Mason package (nushell's `nu --lsp`) are skipped: looking up "" logs an error at every start.
        local ok, pkg = false, nil
        if tool.mason then
          ok, pkg = pcall(registry.get_package, tool.mason)
        end
        -- PATH is searched only for a package that isn't installed: the search takes 14 ms or more on Windows, and an
        -- installed package needs no answer.
        if ok and pkg and not pkg:is_installed() then
          local on_path = tool.only_if_missing ~= nil and Utils.exe.has(tool.only_if_missing)
          if Utils.lsp.wants_install(tool, false, on_path) then
            pkg:install()
          end
        end
      end
    end)
  end,
}
