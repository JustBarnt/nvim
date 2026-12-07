-- The compile_commands.json folder and the toolchain come from lua/utils/clangd.lua, per project root: each root gets
-- its own clangd process, so projects with different toolchains work side by side.
local base = {
  "clangd",
  "--background-index",
  "--clang-tidy",
  "--header-insertion=never",
  "--completion-style=detailed",
  "--function-arg-placeholders=1",
}

---@type vim.lsp.Config
return {
  cmd = function(dispatchers, config)
    -- root_dir below always sets a root: a buffer with none (a loose .cpp outside any project) starts no clangd, as
    -- Neovim activates a server only through on_dir. Each start is recorded for :LspInfo, which can't read a function
    -- cmd.
    local cmd, env = Utils.clangd.command(config.root_dir, base)
    Utils.lsp.record("clangd", config.root_dir, cmd, env)
    return vim.lsp.rpc.start(cmd, dispatchers, { cwd = config.root_dir, env = env })
  end,
  filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
  -- CMakePresets.json marks the root of a CMake project whose database is in a preset's build folder. Without a
  -- marker, the folder of a Visual Studio solution (Utils.clangd.root, shared with the startup notice).
  root_dir = function(buf, on_dir)
    local root = Utils.clangd.root(buf)
    if root then
      on_dir(root)
    end
  end,
}
