-- LSP helpers: what each server was started with, the :LspInfo report built from it, the tools mason installs, and
-- the client capabilities every server gets.

---@class utils.lsp
local M = {}

---@class utils.lsp.Started
---@field cmd string[]
---@field env? table<string, string>

-- What a server's `cmd` function started, keyed by name and root. Neovim keeps only the function in
-- client.config.cmd, so without this nothing can show which executable and environment a client runs with.
---@type table<string, utils.lsp.Started>
M.started = {}

--- Key for M.started: the same server runs once per root, so the name alone would mix up their commands. \0
--- can't occur in a name or a path, so no name and root pair collides with another.
---@param name string
---@param root? string
local function started_key(name, root)
  return name .. "\0" .. (root or "")
end

--- Records the command and environment a server's `cmd` function starts, for :LspInfo.
---@param name string client name, as in vim.lsp.config
---@param root? string the client's root_dir
---@param cmd string[]
---@param env? table<string, string>
function M.record(name, root, cmd, env)
  M.started[started_key(name, root)] = { cmd = vim.deepcopy(cmd), env = env and vim.deepcopy(env) }
end

--- The command and environment a client was started with: its table cmd, else what its cmd function recorded.
---@param client vim.lsp.Client
---@return utils.lsp.Started?
function M.started_by(client)
  local cmd = client.config.cmd
  if type(cmd) == "table" then
    return { cmd = cmd, env = client.config.cmd_env }
  end
  return M.started[started_key(client.name, client.root_dir)]
end

-- Environment values such as INCLUDE and LIB run to hundreds of characters.
local max_value = 120

--- The .exe a Windows .cmd shim runs, such as mason's bin/clangd.CMD:
--- "%dp0%\..\packages\clangd\clangd_23.1.0\bin\clangd.exe" %*, where %dp0% is the shim's own folder.
---@param path string
---@return string?
function M.shim_target(path)
  if not path:lower():match("%.cmd$") and not path:lower():match("%.bat$") then
    return nil
  end
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local content = file:read("*a")
  file:close()
  local relative = content:match('"%%dp0%%[\\/]*([^"]-%.[Ee][Xx][Ee])"')
  if not relative then
    return nil
  end
  local target = vim.fs.joinpath(vim.fs.dirname(path), (relative:gsub("\\", "/")))
  local real = vim.uv.fs_realpath(target)
  return vim.fs.normalize(real or target)
end

--- "clangd version 23.1.0" rather than "clangd clangd version 23.1.0": clangd's version already names it.
---@param server? lsp.ServerInfo
---@return string
local function server_text(server)
  if not (server and server.name) then
    return "(not reported)"
  end
  if not server.version then
    return server.name
  end
  return vim.startswith(server.version, server.name) and server.version or (server.name .. " " .. server.version)
end

--- The :LspInfo report, as markdown lines.
---@param all boolean every client, not only the current buffer's
---@return string[]
function M.info_lines(all)
  local clients = vim.lsp.get_clients(not all and { bufnr = 0 } or nil)
  local lines = {
    all and "# LSP clients" or "# LSP clients in this buffer",
    "",
    "Log: `" .. vim.lsp.log.get_filename() .. "`",
    "",
  }
  local function add(line)
    table.insert(lines, line)
  end
  if #clients == 0 then
    add(all and "No LSP clients are running." or "No LSP clients are attached to this buffer. `:LspInfo!` lists all.")
    return lines
  end

  for _, client in ipairs(clients) do
    add(("## %s (id %d, %s)"):format(client.name, client.id, client:is_stopped() and "stopped" or "running"))
    add("")
    add("- Server: " .. server_text(client.server_info))

    local started = M.started_by(client)
    if started then
      local exe = vim.fn.exepath(started.cmd[1])
      if exe == "" then
        add("- Executable: `" .. started.cmd[1] .. "` (not found on PATH)")
      else
        exe = vim.fs.normalize(exe)
        add("- Executable: `" .. exe .. "`")
        local target = M.shim_target(exe)
        if target then
          add("  - Runs: `" .. target .. "`")
        end
      end
      if #started.cmd > 1 then
        add("- Arguments: `" .. table.concat(started.cmd, " ", 2) .. "`")
      end
      if started.env and next(started.env) then
        add("- Environment:")
        local names = vim.tbl_keys(started.env)
        table.sort(names)
        for _, name in ipairs(names) do
          local value = started.env[name]
          if #value > max_value then
            value = value:sub(1, max_value) .. "…"
          end
          add(("  - `%s=%s`"):format(name, value))
        end
      end
    else
      add("- Executable: (started by a `cmd` function that does not call Utils.lsp.record)")
    end

    add("- Root: " .. (client.root_dir and ("`" .. client.root_dir .. "`") or "(none: single file)"))
    for _, folder in ipairs(client.workspace_folders or {}) do
      add("  - Workspace folder: `" .. vim.uri_to_fname(folder.uri) .. "`")
    end
    local buffers = {}
    for buf in pairs(client.attached_buffers) do
      local name = vim.api.nvim_buf_get_name(buf)
      table.insert(buffers, name ~= "" and vim.fn.fnamemodify(name, ":~:.") or ("[No Name " .. buf .. "]"))
    end
    table.sort(buffers)
    add("- Buffers: " .. (#buffers > 0 and table.concat(buffers, ", ") or "(none)"))
    add("- Filetypes: " .. table.concat(client.config.filetypes or {}, ", "))
    add("- Offset encoding: " .. client.offset_encoding)
    add("")
  end
  return lines
end

--- Shows the :LspInfo report in a float. `q` or <Esc> closes it.
---@param all boolean
function M.info(all)
  local lines = M.info_lines(all)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"

  local widest = 0
  for _, line in ipairs(lines) do
    widest = math.max(widest, vim.api.nvim_strwidth(line))
  end
  local width = math.min(math.max(widest + 2, 60), math.floor(vim.o.columns * 0.9))
  local height = math.max(math.min(#lines, math.floor(vim.o.lines * 0.8)), 1)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = " LspInfo ",
    title_pos = "center",
    style = "minimal",
  })
  vim.wo[win].wrap = true
  vim.wo[win].conceallevel = 2
  for _, key in ipairs { "q", "<Esc>" } do
    vim.keymap.set("n", key, "<Cmd>close<CR>", { buffer = buf, nowait = true, desc = "Close LspInfo" })
  end
end

--- :LspRestart [name]: stops the current buffer's LSP clients (only `name` when given), waits until they have exited,
--- then starts them again in every buffer they served, through vim.lsp.enable's FileType autocmd (group
--- nvim.lsp.enable, which vim.lsp.enable fires itself with :doautoall). A fresh start with the config read again:
--- `:lsp restart clangd` kept a missing header's error after the header was built (2026-12-07), and
--- `:lsp stop clangd | edit` can't be typed, since :lsp takes `|` as a client name.
---@param name? string client name; nil or "" for every client of the buffer
---@return integer restarted the number of clients stopped
function M.restart(name)
  name = name ~= "" and name or nil
  local clients = vim.lsp.get_clients { bufnr = 0, name = name }
  if #clients == 0 then
    vim.notify(
      ("LspRestart: no %sclient attached to this buffer"):format(name and (name .. " ") or ""),
      vim.log.levels.WARN
    )
    return 0
  end
  local buffers, names = {}, {}
  for _, client in ipairs(clients) do
    for buf in pairs(client.attached_buffers) do
      buffers[buf] = true
    end
    table.insert(names, client.name)
    client:stop()
  end
  vim.notify("LspRestart: " .. table.concat(names, ", "))

  -- vim.lsp.start reuses a client of the same name and root that it can find, so wait until every old client is gone
  -- from vim.lsp.get_client_by_id before starting. One that isn't gone within 5 seconds is left: the start may then
  -- reuse it, as :lsp restart would.
  local timer = assert(vim.uv.new_timer())
  local waited = 0
  timer:start(
    50,
    50,
    vim.schedule_wrap(function()
      waited = waited + 50
      local running = vim.tbl_filter(function(client)
        return vim.lsp.get_client_by_id(client.id) ~= nil
      end, clients)
      if #running > 0 and waited < 5000 then
        return
      end
      timer:stop()
      timer:close()
      for buf in pairs(buffers) do
        if vim.api.nvim_buf_is_valid(buf) then
          vim.api.nvim_exec_autocmds("FileType", { group = "nvim.lsp.enable", buffer = buf })
        end
      end
    end)
  )
  return #clients
end

--- Whether mason should install a tool. A tool with `only_if_missing` is installed only when no such executable is
--- on PATH, so a system install (LLVM's or Visual Studio's clangd) wins when present.
---@param tool user.Tool
---@param installed boolean the mason package is already installed
---@param on_path boolean the `only_if_missing` executable is on PATH
---@return boolean
function M.wants_install(tool, installed, on_path)
  if not tool.mason or installed then
    return false
  end
  return not (tool.only_if_missing and on_path)
end

--- Client capabilities for every server: Neovim's, folding ranges, and blink.cmp's completion support.
---@return lsp.ClientCapabilities
function M.capabilities()
  local capabilities = vim.lsp.protocol.make_client_capabilities()
  capabilities.textDocument.foldingRange = {
    dynamicRegistration = true,
    lineFoldingOnly = true,
  }
  capabilities.textDocument.semanticTokens.multilineTokenSupport = true
  capabilities.textDocument.completion.completionItem.snippetSupport = true

  local ok, blink = pcall(require, "blink.cmp")
  if ok then
    capabilities = blink.get_lsp_capabilities(capabilities)
  end
  return capabilities
end

--- Turns on what each server supports, for one buffer.
---@param client vim.lsp.Client
---@param buf integer
function M.enable_features(client, buf)
  local methods = vim.lsp.protocol.Methods

  if client:supports_method(methods.textDocument_completion, buf) then
    vim.bo[buf].omnifunc = "v:lua.vim.lsp.omnifunc"
  end
  if client:supports_method(methods.textDocument_definition, buf) then
    vim.bo[buf].tagfunc = "v:lua.vim.lsp.tagfunc"
  end
  if client:supports_method(methods.textDocument_documentColor, buf) then
    pcall(vim.lsp.document_color.enable, true, buf, { style = "virtual" })
  end
  if client:supports_method(methods.textDocument_codeLens, buf) then
    pcall(vim.lsp.codelens.enable, true, { bufnr = buf })
  end

  -- Highlight the symbol under the cursor while it rests, clear it when the cursor moves.
  if client:supports_method(methods.textDocument_documentHighlight, buf) then
    local group = vim.api.nvim_create_augroup("barnt/lsp_doc_highlight_" .. buf, { clear = true })
    vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
      group = group,
      buffer = buf,
      desc = "Highlight the symbol under the cursor",
      callback = vim.lsp.buf.document_highlight,
    })
    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
      group = group,
      buffer = buf,
      desc = "Clear symbol highlights",
      callback = vim.lsp.buf.clear_references,
    })
  end
end

--- LSP keys for one buffer. Goto and symbol keys open snacks pickers; gra opens tiny-code-action.
---@param buf integer
---@param client_name string
function M.set_keymaps(buf, client_name)
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc })
  end
  ---@param name string snacks picker
  local function picker(name)
    return function()
      Snacks.picker[name]()
    end
  end

  -- stylua: ignore start
  map("n", "K",   vim.lsp.buf.hover,                 "Hover")
  map("i", "<C-s>", vim.lsp.buf.signature_help,       "Signature Help")
  map("n", "grn", vim.lsp.buf.rename,                "Symbol Rename")
  map("n", "grh", vim.lsp.buf.typehierarchy,         "Show Type Hierarchy")
  map("n", "gd",  picker("lsp_definitions"),         "Goto Definition")
  map("n", "gD",  picker("lsp_declarations"),        "Goto Declaration")
  map("n", "grr", picker("lsp_references"),          "Goto References")
  map("n", "grt", picker("lsp_type_definitions"),    "Goto Type Definition")
  map("n", "gri", picker("lsp_implementations"),     "Goto Implementation")
  map("n", "grc", picker("lsp_incoming_calls"),      "Incoming Calls")
  map("n", "gro", picker("lsp_outgoing_calls"),      "Outgoing Calls")
  map("n", "grs", picker("lsp_symbols"),             "Document Symbols")
  map({ "n", "v" }, "gra", function() require("tiny-code-action").code_action() end, "Code Actions")
  -- stylua: ignore end

  if client_name ~= "rust-analyzer" then
    return
  end

  -- Rust keys live under <leader>R, so <leader>rw stays replace-word in Rust buffers too.
  local function rust(args)
    return function()
      vim.cmd.RustLsp(args)
    end
  end
  -- stylua: ignore start
  map({ "n", "v" }, "gra", rust("codeAction"),               "Rust Code Actions")
  map("n", "K",            rust({ "hover", "actions" }),     "Rust Hover")
  map("n", "J",            rust("joinLines"),                "Join Lines")
  map("n", "<leader>Rr",   rust("runnables"),                "Show All Runnables")
  map("n", "<leader>RR",   rust({ "runnables", bang = true }), "Rerun Last Runnable")
  map("n", "<leader>Ru",   rust("run"),                      "Run (Current Position)")
  map("n", "<leader>Rd",   rust("debuggables"),              "Debuggables")
  map("n", "<leader>RD",   rust({ "debuggables", bang = true }), "Rerun Last Debuggable")
  map("n", "<leader>Rb",   rust("debug"),                    "Debug (current context)")
  map("n", "<leader>Rt",   rust("testables"),                "Testables")
  map("n", "<leader>RT",   rust({ "testables", bang = true }), "Rerun Last Testable")
  map("n", "<leader>Re",   rust("explainError"),             "Explain Error")
  map("n", "<leader>RE",   rust({ "explainError", "cycle" }), "Explain Error (cycle)")
  map("n", "<leader>Rc",   rust("openCargo"),                "Open Cargo.toml")
  map("n", "<leader>Rs",   rust("syntaxTree"),               "Syntax Tree")
  map("n", "<leader>Rw",   rust("reloadWorkspace"),          "Reload Workspace")
  map("n", "<leader>RS",   rust("ssr"),                      "Structural Search Replace")
  map("n", "<leader>RW",   rust("workspaceSymbol"),          "Workspace Symbol")
  map("n", "<leader>Rg",   rust("relatedDiagnostics"),       "Related Diagnostics")
  -- stylua: ignore end
end

return M
