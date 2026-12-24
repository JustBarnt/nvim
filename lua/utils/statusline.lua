-- The statusline (terminal only: VSNeo would draw it inside Visual Studio). Set in lua/user/options.lua.
--
-- To change it, edit M.layout: where each component sits, and its score. When the line is wider than the screen,
-- the lowest score drops first, and on a tie the one further right. A component is a function in `components`
-- returning segments, or nil when it has nothing to show.
local icons = require("utils.statusline-icons")

---@class utils.statusline
local M = {}

-- Left to right in each section. { name, score }: when the line does not fit, the lowest score drops first.
-- Scores leave gaps, so a new component slots in between without renumbering.
M.layout = {
  left = { { "mode", 100 }, { "branch", 50 }, { "file", 90 } },
  center = { { "macro", 65 }, { "dap", 45 }, { "lsp_progress", 30 } },
  right = {
    { "diagnostics", 70 },
    { "selection", 60 },
    { "wordcount", 25 },
    { "format", 40 },
    { "build", 35 },
    { "indent", 10 },
    { "lsp_clients", 15 },
    { "npp", 75 },
    { "position", 80 },
    { "clock", 20 },
  },
}

---@class StatuslineSegment
---@field text string plain text; % is escaped when the line is built
---@field hl? string highlight group, default StatusLine
---@field click? string function a mouse click on the text calls (%@...@): a Vim function or v:lua.<expr>

-- ╭─────────────────────────────────────────────────────────╮
-- │ Fitting                                                 │
-- ╰─────────────────────────────────────────────────────────╯

---@class StatuslineItem
---@field name string
---@field score integer
---@field width integer display width, 0 when the component shows nothing

--- Which components to show when they must fit in `available` columns. Pure: takes widths, returns names.
--- Items are in screen order, left to right. Shown components are separated by one space.
---@param items StatuslineItem[]
---@param available integer
---@return table<string, boolean> shown
function M.fit(items, available)
  local shown = {}
  local total, count = 0, 0
  for _, item in ipairs(items) do
    if item.width > 0 then
      shown[item.name] = true
      total = total + item.width
      count = count + 1
    end
  end

  -- One space between neighbours, plus one before each %= gap.
  local function used()
    return total + math.max(count - 1, 0) + 2
  end

  while used() > available and count > 0 do
    local drop
    for i, item in ipairs(items) do
      -- `<=` so that on a tie the later item (further right) wins the drop.
      if shown[item.name] and (not drop or item.score <= items[drop].score) then
        drop = i
      end
    end
    shown[items[drop].name] = nil
    total = total - items[drop].width
    count = count - 1
  end
  return shown
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ Highlights                                              │
-- ╰─────────────────────────────────────────────────────────╯

--- A highlight group's resolved colours, links followed. The statusline's colours are taken from the theme's own
--- groups (LineNr, Diagnostic*, diff*), so it matches whatever colour scheme is loaded instead of hard-coding one.
---@param group string
---@return vim.api.keyset.get_hl_info
local function get_hl(group)
  return vim.api.nvim_get_hl(0, { name = group, link = false, create = false })
end

-- Mode family -> where its color comes from. Drives the mode block and the clock.
local mode_colors = {
  Normal = { group = "StatusLine", attr = "fg" },
  Pending = { group = "Comment", attr = "fg" },
  Visual = { group = "SpecialKey", attr = "fg" },
  Insert = { group = "diffAdded", attr = "fg" },
  Command = { group = "Number", attr = "fg" },
  Replace = { group = "Constant", attr = "fg" },
}

--- Defines the StatusLine* groups from the current theme. The mode block inverts StatusLine (its background as the
--- text colour) over the mode family's colour, so it reads as a solid tab. Run at setup and again on ColorScheme,
--- since every colour comes from the scheme loaded at the time.
local function set_highlights()
  local sl = get_hl("StatusLine")
  local groups = {
    StatusLineModeOther = { link = "StatusLine" },
    StatusLineBold = { bold = true },
    StatusLineDim = { fg = get_hl("LineNr").fg },
    StatusLineDimItalic = { fg = get_hl("LineNr").fg, italic = true },
    StatusLineDiffAdded = { fg = get_hl("diffAdded").fg },
    StatusLineDiffChanged = { fg = get_hl("diffChanged").fg },
    StatusLineDiffRemoved = { fg = get_hl("diffRemoved").fg },
    StatusLineError = { fg = get_hl("DiagnosticError").fg },
    StatusLineWarn = { fg = get_hl("DiagnosticWarn").fg },
  }
  for name, source in pairs(mode_colors) do
    groups["StatusLineMode" .. name] = { fg = sl.bg, bg = get_hl(source.group)[source.attr] }
  end
  for group, opts in pairs(groups) do
    vim.api.nvim_set_hl(0, group, opts)
  end
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ Components                                              │
-- ╰─────────────────────────────────────────────────────────╯

-- stylua: ignore
local modes = {
  ["n"] = { "NORMAL", "Normal" }, ["niI"] = { "NORMAL", "Normal" }, ["niR"] = { "NORMAL", "Normal" },
  ["niV"] = { "NORMAL", "Normal" }, ["nt"] = { "NORMAL", "Normal" }, ["ntT"] = { "NORMAL", "Normal" },
  ["no"] = { "OP-PENDING", "Pending" }, ["nov"] = { "OP-PENDING", "Pending" },
  ["noV"] = { "OP-PENDING", "Pending" }, ["no\22"] = { "OP-PENDING", "Pending" },
  ["v"] = { "VISUAL", "Visual" }, ["vs"] = { "VISUAL", "Visual" }, ["V"] = { "V-LINE", "Visual" },
  ["Vs"] = { "V-LINE", "Visual" }, ["\22"] = { "V-BLOCK", "Visual" }, ["\22s"] = { "V-BLOCK", "Visual" },
  ["s"] = { "SELECT", "Insert" }, ["S"] = { "S-LINE", "Normal" }, ["\19"] = { "S-BLOCK", "Normal" },
  ["i"] = { "INSERT", "Insert" }, ["ic"] = { "INSERT", "Insert" }, ["ix"] = { "INSERT", "Insert" },
  ["R"] = { "REPLACE", "Replace" }, ["Rc"] = { "REPLACE", "Replace" }, ["Rx"] = { "REPLACE", "Replace" },
  ["Rv"] = { "V-REPLACE", "Replace" }, ["Rvc"] = { "V-REPLACE", "Replace" }, ["Rvx"] = { "V-REPLACE", "Replace" },
  ["c"] = { "COMMAND", "Command" }, ["cv"] = { "EX", "Command" }, ["ce"] = { "EX", "Command" },
  -- "r" is the hit-enter prompt, not replace mode.
  ["r"] = { "PROMPT", "Normal" }, ["rm"] = { "MORE", "Normal" }, ["r?"] = { "CONFIRM", "Normal" },
  ["!"] = { "SHELL", "Normal" }, ["t"] = { "TERMINAL", "Command" },
}

--- The current mode's label and family (Normal, Insert, Visual...), from the `modes` table. Modes Neovim adds later
--- show as UNKNOWN in the neutral colour rather than breaking the line.
---@return string name, string family
local function current_mode()
  local m = modes[vim.api.nvim_get_mode().mode]
  if not m then
    return "UNKNOWN", "Other"
  end
  return m[1], m[2]
end

--- A segment for an icon from utils.statusline-icons, in the icon's own highlight group.
---@param icon CustomIcon
---@return StatuslineSegment
local function icon(icon)
  return { text = icon.symbol, hl = icon.group }
end

-- Word count is costly in big buffers, so it is cached until the buffer changes.
---@type table<integer, { tick: integer, words: integer }>
local word_cache = {}

---@type { client?: string, title?: string }
local progress = {}

---@type table<string, fun(): StatuslineSegment[]?>
local components = {}

--- The mode block on the left, coloured by its family (StatusLineMode<family>).
function components.mode()
  local name, family = current_mode()
  return { { text = " " .. name .. " ", hl = "StatusLineMode" .. family } }
end

--- The branch and the buffer's added, changed and removed counts, from buffer variables: gitsigns' in a git
--- repository, else svn-signs.nvim's branch and mini.diff's summary (:h svnsigns-variables). No call of its own, and
--- nothing outside a repository or working copy. A count of 0 is left out.
function components.branch()
  local head, diff = vim.b.gitsigns_head, vim.b.gitsigns_status_dict or {}
  if not head or head == "" then
    head = vim.b.svnsigns_branch
    local summary = vim.b.minidiff_summary or {}
    diff = { added = summary.add, changed = summary.change, removed = summary.delete }
  end
  if not head or head == "" then
    return nil
  end
  local segments = { icon(icons.misc.branch), { text = head } }
  for _, part in ipairs { { "added", "+", "Added" }, { "changed", "~", "Changed" }, { "removed", "-", "Removed" } } do
    local count = diff[part[1]]
    if count and count > 0 then
      table.insert(segments, { text = " " .. part[2] .. count, hl = "StatusLineDiff" .. part[3] })
    end
  end
  return segments
end

--- The file's path relative to the cwd (~ for home), [+] when modified and [RO] when it can't be changed.
function components.file()
  local name = vim.fn.expand("%:~:.")
  local segments = { { text = name ~= "" and name or "[No Name]" } }
  if vim.bo.modified then
    table.insert(segments, { text = " [+]", hl = "StatusLineDiffAdded" })
  end
  if vim.bo.readonly or not vim.bo.modifiable then
    table.insert(segments, { text = " [RO]", hl = "StatusLineDim" })
  end
  return segments
end

--- The register while a macro records, in the error colour: easy to forget otherwise. RecordingEnter and
--- RecordingLeave redraw the line (see setup), so it shows and goes the moment recording starts and stops.
function components.macro()
  local reg = vim.fn.reg_recording()
  if reg == "" then
    return nil
  end
  return { { text = "@" .. reg, hl = "StatusLineError" } }
end

--- The debug session's status while one runs. Only when nvim-dap is already loaded: requiring it here would load
--- the debugger on the first redraw of every session.
function components.dap()
  if not package.loaded["dap"] then
    return nil
  end
  local status = require("dap").status()
  if status == "" then
    return nil
  end
  return { icon(icons.misc.bug), { text = status } }
end

--- A language server's current progress title (indexing, loading the workspace), from the LspProgress autocmd in
--- setup. Hidden in insert mode.
function components.lsp_progress()
  if not (progress.client and progress.title) or vim.startswith(vim.api.nvim_get_mode().mode, "i") then
    return nil
  end
  return {
    icon(icons.misc.lsp),
    { text = progress.client .. ": ", hl = "StatusLineDim" },
    { text = progress.title, hl = "StatusLineDimItalic" },
  }
end

--- The buffer's error and warning counts. Hints and information are left out, to keep the line to what needs
--- attention.
function components.diagnostics()
  local counts = vim.diagnostic.count(0)
  local segments = {}
  local errors, warns = counts[vim.diagnostic.severity.ERROR], counts[vim.diagnostic.severity.WARN]
  if errors and errors > 0 then
    vim.list_extend(segments, { icon(icons.diagnostics.ERROR), { text = tostring(errors), hl = "StatusLineError" } })
  end
  if warns and warns > 0 then
    if #segments > 0 then
      table.insert(segments, { text = " " })
    end
    vim.list_extend(segments, { icon(icons.diagnostics.WARN), { text = tostring(warns), hl = "StatusLineWarn" } })
  end
  return #segments > 0 and segments or nil
end

--- In visual mode, the lines and characters selected; nothing otherwise.
function components.selection()
  local mode = vim.fn.mode()
  if not mode:match("^[vV\22]") then
    return nil
  end
  local lines = math.abs(vim.fn.line("v") - vim.fn.line(".")) + 1
  local chars = vim.fn.wordcount().visual_chars or 0
  return { { text = ("%d lines %d chars"):format(lines, chars), hl = "StatusLineBold" } }
end

--- The word count, in Markdown only, cached per buffer by changedtick: wordcount() walks the whole buffer, and the
--- statusline redraws on every cursor move.
function components.wordcount()
  if vim.bo.filetype ~= "markdown" then
    return nil
  end
  local buf = vim.api.nvim_get_current_buf()
  local tick = vim.b.changedtick
  local cached = word_cache[buf]
  if not cached or cached.tick ~= tick then
    cached = { tick = tick, words = vim.fn.wordcount().words }
    word_cache[buf] = cached
  end
  return { { text = cached.words .. "w", hl = "StatusLineDim" } }
end

--- Shown only when unusual: anything but unix line endings in utf-8 without a BOM.
function components.format()
  local parts = {}
  local ff = vim.bo.fileformat
  if ff ~= "unix" then
    table.insert(parts, ff == "dos" and "CRLF" or "CR")
  end
  local enc = vim.bo.fileencoding ~= "" and vim.bo.fileencoding or vim.o.encoding
  if enc ~= "utf-8" then
    table.insert(parts, enc)
  end
  if vim.bo.bomb then
    table.insert(parts, "BOM")
  end
  if #parts == 0 then
    return nil
  end
  return { { text = table.concat(parts, " "), hl = "StatusLineWarn" } }
end

--- Spaces or tabs and their width, so a file indented differently from the usual shows it at a glance.
function components.indent()
  local kind = vim.bo.expandtab and "spaces" or "tabs"
  local size = vim.bo.expandtab and vim.fn.shiftwidth() or vim.bo.tabstop
  return { { text = kind .. ":" .. size, hl = "StatusLineDim" } }
end

--- The language servers attached to the buffer, by name.
function components.lsp_clients()
  local names = vim.tbl_map(function(c)
    return c.name
  end, vim.lsp.get_clients { bufnr = 0 })
  if #names == 0 then
    return nil
  end
  return { icon(icons.misc.lsp), { text = table.concat(names, ", "), hl = "StatusLineDim" } }
end

--- What a build of the buffer uses. C and C++: the Configuration|Platform :VcxprojDatabase built clangd's database
--- with (lua/utils/vcxproj.lua); a click picks another. C#: easy-dotnet's active project and launch profile, from its
--- server's activeProject/changed notification: server 3.4 sends it once a run or debug sets the startup project, and
--- again at each start (3.0 never did). Empty until then. easy-dotnet keeps no build configuration (Debug or Release
--- is an argument to each command) and has no call to switch the project, so that one has no click.
function components.build()
  local ft = vim.bo.filetype
  if ft == "c" or ft == "cpp" then
    local config = require("utils.vcxproj").status(0)
    return config and { { text = config, hl = "StatusLineDim", click = "v:lua.require'utils.vcxproj'.click" } } or nil
  elseif ft == "cs" and package.loaded["easy-dotnet"] then
    local text = require("easy-dotnet").lualine.active_project()
    return text ~= "" and { { text = text, hl = "StatusLineDim" } } or nil
  end
end

--- The cursor's Notepad++ line in a log whose line numbers differ from Notepad++'s (npp-lines.nvim).
--- Nothing on a machine without the plugin.
function components.npp()
  local ok, npp = pcall(require, "npplines")
  local text = ok and npp.status()
  return text and { { text = text, hl = "StatusLineDim" } } or nil
end

--- Where the cursor is: TOP, BOT or a percentage, then line:column. The column is the screen column (virtcol),
--- so a tab or a wide character counts as wide as it looks.
function components.position()
  local cur, total = vim.fn.line("."), vim.fn.line("$")
  local pct = cur == 1 and "TOP" or cur == total and "BOT" or ("%2d%%"):format(math.floor(cur / total * 100))
  return { { text = ("%s %d:%d"):format(pct, cur, vim.fn.virtcol(".")), hl = "StatusLineBold" } }
end

--- The time, in the mode's colour so the right end matches the mode block on the left.
function components.clock()
  local _, family = current_mode()
  return { { text = " " .. os.date("%H:%M") .. " ", hl = "StatusLineMode" .. family } }
end

M.components = components

-- ╭─────────────────────────────────────────────────────────╮
-- │ Render                                                  │
-- ╰─────────────────────────────────────────────────────────╯

--- Segments as a statusline string: each in its highlight group (%#Group#), with % doubled so text such as `100%`
--- isn't read as a statusline item, and the default group restored at the end. A segment with `click` is wrapped in
--- %@...@ and %X, so a click on it calls that function.
---@param segments StatuslineSegment[]
---@return string
local function serialize(segments)
  local out = {}
  for _, seg in ipairs(segments) do
    local text = seg.text:gsub("%%", "%%%%")
    if seg.click then
      text = "%@" .. seg.click .. "@" .. text .. "%X"
    end
    table.insert(out, "%#" .. (seg.hl or "StatusLine") .. "#" .. text)
  end
  return table.concat(out) .. "%#StatusLine#"
end

--- Display width of a statusline string: highlight codes count 0, icons and wide characters their real width.
---@param str string
---@return integer
local function width(str)
  return vim.api.nvim_eval_statusline(str, {}).width
end

--- The whole line, as 'statusline' evaluates it: every component built and measured, M.fit choosing what fits the
--- window's width by score, then the sections joined with %= between them. A component that errors shows nothing
--- (pcall), so one broken component never takes the statusline down.
function M.render()
  local items, strings, sections = {}, {}, {}
  for _, section in ipairs { "left", "center", "right" } do
    sections[section] = {}
    for _, entry in ipairs(M.layout[section]) do
      local name, score = entry[1], entry[2]
      local ok, segments = pcall(components[name])
      local str = ok and segments and serialize(segments) or ""
      strings[name] = str
      table.insert(sections[section], name)
      table.insert(items, { name = name, score = score, width = str ~= "" and width(str) or 0 })
    end
  end

  local shown = M.fit(items, vim.o.columns)
  local function join(section)
    local parts = {}
    for _, name in ipairs(sections[section]) do
      if shown[name] then
        table.insert(parts, strings[name])
      end
    end
    return table.concat(parts, " ")
  end
  return join("left") .. "%=" .. join("center") .. "%=" .. join("right")
end

--- Highlights, and the redraws Neovim doesn't do on its own: after git signs update, when a macro starts or stops,
--- and on LSP progress. Terminal only; lua/user/options.lua points 'statusline' at M.render.
function M.setup()
  set_highlights()
  local group = vim.api.nvim_create_augroup("barnt/statusline", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, desc = "Statusline colors", callback = set_highlights })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = { "GitSignsUpdate", "MiniDiffUpdated" },
    desc = "Redraw the statusline for git and SVN changes",
    command = "redrawstatus",
  })
  vim.api.nvim_create_autocmd("RecordingEnter", {
    group = group,
    desc = "Show the macro register",
    command = "redrawstatus",
  })
  vim.api.nvim_create_autocmd("RecordingLeave", {
    group = group,
    desc = "Hide the macro register",
    -- reg_recording() still returns the register during RecordingLeave, so redraw after it.
    callback = vim.schedule_wrap(function()
      vim.cmd.redrawstatus()
    end),
  })
  vim.api.nvim_create_autocmd("LspProgress", {
    group = group,
    pattern = { "begin", "end" },
    desc = "LSP progress in the statusline",
    callback = function(args)
      local client = args.data and vim.lsp.get_client_by_id(args.data.client_id)
      local value = args.data and args.data.params and args.data.params.value or {}
      if value.kind == "end" then
        progress = {}
      else
        progress = { client = client and client.name, title = value.title }
      end
      vim.cmd.redrawstatus()
    end,
  })
end

return M
