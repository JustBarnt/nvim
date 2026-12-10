-- The compile_commands.json folder and the toolchain come from lua/utils/clangd.lua, per project root: each root gets
-- its own clangd process, so projects with different toolchains work side by side. The flags are Utils.clangd.base,
-- shared with :ClangdCheck so it parses files as the editor does.

---@type vim.lsp.Config
return {
  cmd = function(dispatchers, config)
    -- root_dir below always sets a root: a buffer with none (a loose .cpp outside any project) starts no clangd, as
    -- Neovim activates a server only through on_dir. Each start is recorded for :LspInfo, which can't read a function
    -- cmd.
    local cmd, env = Utils.clangd.command(config.root_dir, Utils.clangd.base)
    Utils.lsp.record("clangd", config.root_dir, cmd, env)
    return vim.lsp.rpc.start(cmd, dispatchers, { cwd = config.root_dir, env = env })
  end,
  filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
  -- CMakePresets.json marks the root of a CMake project whose database is in a preset's build folder. Without a
  -- marker, the folder of a Visual Studio solution (Utils.clangd.root, shared with the startup notice).
  root_dir = function(buf, on_dir)
    local root = Utils.clangd.root(buf)
    if not root then
      return
    end
    -- clangd starts once vcvarsall.bat's environment is ready (about 2 s the first time per toolchain), and Neovim
    -- stays usable meanwhile: cmd above can't wait without freezing it, so it gets the environment from the cache.
    vim.async.run(function()
      local ok, err = vim.async.pawait(vim.async.run(Utils.clangd.prepare, root))
      vim.async.await(1, vim.schedule)
      if not ok then
        -- cmd runs vcvarsall.bat itself then, blocking as before.
        vim.notify("clangd: preparing the MSVC environment failed: " .. tostring(err), vim.log.levels.WARN)
      end
      on_dir(root)
    end)
  end,
}
