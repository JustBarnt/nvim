-- qmlls from the Qt installation (QTDIR, else the newest in C:\Qt), with Waku's modules and Qt's docs
-- (lua/utils/qml.lua says why it can't be Mason's).
return {
  -- A Waku config home is the folder with shell.qml: as the root, each shell gets its own qmlls with its own modules
  -- folder on the import path.
  root_markers = { "shell.qml", ".git" },
  cmd = function(dispatchers, config)
    local cmd = Utils.qml.cmd(config.root_dir)
    -- Recorded for :LspInfo, which can't read a function cmd.
    Utils.lsp.record("qmlls", config.root_dir, cmd)
    return vim.lsp.rpc.start(cmd, dispatchers)
  end,
  on_attach = function(_, buf)
    Utils.qml.check_buffer(buf)
  end,
}
