-- snacks: pickers, explorer, notifications, input, terminal and smaller UI pieces. Loaded first: other plugins and
-- keys call Snacks.*, and its notifier replaces vim.notify early.

-- In a split terminal, <C-h/j/k/l> leave the terminal; in a floating one they pass through to the program.
local function term_nav(dir)
  ---@param self snacks.terminal
  return function(self)
    return self:is_floating() and "<c-" .. dir .. ">" or vim.schedule(function()
      vim.cmd.wincmd(dir)
    end)
  end
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ Terminals                                               │
-- ╰─────────────────────────────────────────────────────────╯
-- A terminal is identified by its command, folder and the count typed before the key, so `2<C-/>` is a second
-- terminal. Each keeps running while hidden. Split terminals show "<count>: <program>" in their window bar (snacks).

--- The project root of the current buffer, else Neovim's current folder.
local function project_root()
  return vim.fs.root(0, { ".git", "CMakePresets.json", "compile_commands.json", ".clangd" }) or vim.fn.getcwd()
end

---@param position "bottom"|"float"|"right"
---@param opts? { cmd?: string[], here?: boolean } here: Neovim's current folder instead of the project root
local function toggle_terminal(position, opts)
  opts = opts or {}
  return function()
    Snacks.terminal.toggle(opts.cmd, {
      cwd = opts.here and vim.fn.getcwd() or project_root(),
      -- These are interactive shells: `exit` means done, so the window closes with the shell. (Builds, whose output
      -- should stay readable, are overseer's job in 5d.)
      auto_close = true,
      win = { position = position },
    })
  end
end

--- <C-/>: from a file, toggles the bottom terminal in the project root. From inside any terminal, hides it.
--- Hiding by window rather than by toggling again, because inside a terminal the "project root" is not the one the
--- terminal was opened from, so toggle would open a different terminal instead.
local function toggle_or_hide()
  if vim.bo.filetype == "snacks_terminal" then
    -- pcall: Neovim cannot hide its last window, and then there is nothing to go back to anyway.
    pcall(vim.api.nvim_win_hide, 0)
    return
  end
  toggle_terminal("bottom")()
end

--- Picker of the open terminals; picking one shows and focuses it.
local function pick_terminal()
  local items = {}
  for _, term in ipairs(Snacks.terminal.list()) do
    local info = vim.b[term.buf].snacks_terminal or {}
    local title = vim.b[term.buf].term_title or ""
    table.insert(items, { text = ("%s: %s"):format(info.id or "?", title), term = term })
  end
  Snacks.picker.pick {
    title = "Terminals",
    items = items,
    format = "text",
    layout = "select",
    confirm = function(picker, item)
      picker:close()
      if item then
        item.term:show()
        item.term:focus()
      end
    end,
  }
end

-- ╭─────────────────────────────────────────────────────────╮
-- │ Previews                                                │
-- ╰─────────────────────────────────────────────────────────╯

-- Lines shown around a grep match in a large file, and from the top of a large file without one.
local CONTEXT, HEAD = 30, 100

--- Large files (over previewers.file.max_size): instead of snacks' "large file" message, show only part of the
--- file: CONTEXT lines around a grep match, else the first HEAD lines. utils/files reads just those lines, seeking
--- to a recorded offset, so the file is never loaded whole.
---@param ctx snacks.picker.preview.ctx
---@param path string
---@param total integer the file's line count
local function preview_large(ctx, path, total)
  local file_opts = ctx.picker.opts.previewers.file
  local pos = ctx.item.pos
  local target = pos and pos[1] or 1
  local first = pos and math.max(1, target - CONTEXT) or 1
  local last = pos and math.min(total, target + CONTEXT) or math.min(total, HEAD)

  local lines = Utils.files.read_lines(path, first, last, file_opts.max_line_length)
  if not lines then
    return ctx.preview:notify("cannot read " .. path, "error")
  end
  ctx.preview:set_title(("%s - %d lines (%d-%d)"):format(vim.fs.basename(path), total, first, last))
  ctx.preview:set_lines(lines)
  ctx.preview:highlight { file = path, ft = file_opts.ft }

  -- snacks' loc() would use the real line number as a line of this short buffer, so place the cursor here.
  local win = ctx.preview.win.win
  local row = math.min(target - first + 1, #lines)
  if win and vim.api.nvim_win_is_valid(win) and row >= 1 then
    pcall(vim.api.nvim_win_set_cursor, win, { row, pos and pos[2] or 0 })
    vim.api.nvim_win_call(win, function()
      vim.cmd("norm! zz")
    end)
    ctx.preview:wo { cursorline = pos ~= nil }
  end
end

--- snacks' file preview, with the file's line count in the title ("clangd.lua - 412 lines"). Counts only the file
--- being previewed, not every row in the list. Files over previewers.file.max_size get preview_large instead of
--- snacks' "large file" message.
---@param ctx snacks.picker.preview.ctx
local function preview_with_line_count(ctx)
  local path = Snacks.picker.util.path(ctx.item)
  local lines = path and Utils.files.line_count(path)
  if not lines then
    return Snacks.picker.preview.file(ctx)
  end
  local stat = vim.uv.fs_stat(path)
  if stat and stat.size > ctx.picker.opts.previewers.file.max_size then
    return preview_large(ctx, path, lines)
  end
  ctx.item.preview_title = ("%s - %d lines"):format(vim.fs.basename(path), lines)
  return Snacks.picker.preview.file(ctx)
end

-- stylua: ignore
local keys = {
  -- Most used
  { "<leader>.",  function() Snacks.scratch.open() end,              desc = "Scratch Buffer" },
  { "<leader>e",  function() Snacks.explorer() end,                  desc = "File Explorer" },
  { "<leader>:",  function() Snacks.picker.command_history() end,    desc = "Command History" },
  { "g/",         function() Utils.solution_files.grep() end,        desc = "Grep (solution or folder)" },
  { "[[",         function() Snacks.words.jump(-vim.v.count1) end,   desc = "Previous Reference" },
  { "]]",         function() Snacks.words.jump(vim.v.count1) end,    desc = "Next Reference" },

  -- Buffers (moved off <leader>d, which is debug only)
  { "<leader>bd", function() Snacks.bufdelete() end,                 desc = "Delete Buffer" },
  { "<leader>bo", function() Snacks.bufdelete.other() end,           desc = "Delete Other Buffers" },

  -- Find
  { "<leader>ff", function() Utils.solution_files.files() end,       desc = "Files (solution or folder)" },
  { "<leader>fp", function() Snacks.picker.projects() end,           desc = "Projects" },

  -- Git
  { "<leader>gsd", function() Snacks.picker.git_diff() end,          desc = "Search Git Diffs" },

  -- Search
  { '<leader>s"', function() Snacks.picker.registers() end,          desc = "Registers" },
  { "<leader>s/", function() Snacks.picker.search_history() end,     desc = "Search History" },
  { "<leader>sl", function() Snacks.picker.lines() end,              desc = "Buffer Lines" },
  { "<leader>sb", function() Snacks.picker.grep_buffers() end,       desc = "Grep Buffers" },
  { "<leader>sw", function() Utils.solution_files.grep_word() end,   desc = "Grep Word (solution or folder)" },
  { "<leader>sd", function() Snacks.picker.diagnostics_buffer() end, desc = "Buffer Diagnostics" },
  { "<leader>sh", function() Snacks.picker.help() end,               desc = "Help Pages" },
  { "<leader>sH", function() Snacks.picker.highlights() end,         desc = "Highlights" },
  { "<leader>sn", function() Snacks.picker.notifications() end,      desc = "Notifications" },

  -- Terminal. <C-_> too: some terminals (WezTerm, Windows Terminal) send <C-/> as <C-_>; rex sends <C-/> itself.
  { "<C-/>",      toggle_or_hide,                       mode = { "n", "t" }, desc = "Toggle Terminal" },
  { "<C-_>",      toggle_or_hide,                       mode = { "n", "t" }, desc = "Toggle Terminal" },
  { "<leader>tt", toggle_terminal("bottom"),                         desc = "Terminal (project root)" },
  { "<leader>tT", toggle_terminal("bottom", { here = true }),        desc = "Terminal (current folder)" },
  { "<leader>tf", toggle_terminal("float"),                          desc = "Terminal (floating)" },
  { "<leader>tv", toggle_terminal("right"),                          desc = "Terminal (right split)" },
  -- A list, not a string: a string command runs through 'shell' (Nushell), a list starts pwsh directly.
  { "<leader>tp", toggle_terminal("bottom", { cmd = { "pwsh" } }),  desc = "PowerShell Terminal" },
  { "<leader>sT", pick_terminal,                                     desc = "Terminals" },

  -- Misc
  { "<leader>cr", function() Snacks.debug.run() end,                 desc = "Execute Lua Code" },
}

return {
  "folke/snacks.nvim",
  priority = 1000,
  lazy = false,
  keys = keys,
  ---@type snacks.Config
  opts = {
    animate = { enabled = true },
    bufdelete = { enabled = true },
    explorer = { enabled = true, replace_netrw = true, trash = true },
    input = { enabled = true },
    image = { enabled = true },
    lazygit = { enabled = vim.fn.executable("lazygit") == 1 },
    -- Top right, bordered with the level as a coloured title, so a notification stands out from the code; wide and
    -- wrapped (styles.notification below), so a long message shows whole. <leader>sn lists them afterwards.
    notifier = {
      enabled = true,
      style = "compact",
      top_down = true,
      width = { min = 50, max = 0.6 },
      height = { min = 1, max = 0.6 },
      timeout = 5000,
      refresh = 50,
    },
    styles = {
      -- snacks cuts long lines by default; the notifier sizes its window for wrapped ones.
      notification = { wo = { wrap = true } },
    },
    picker = {
      enabled = true,
      debug = { score = true },
      formatters = {
        file = {
          filename_first = true,
        },
      },
      icons = {
        ui = {
          live = " (Live)",
        },
      },
      previewers = {
        diff = { cmd = "delta" },
        file = {
          -- Larger files get the partial preview (preview_large above) in files and grep pickers; other pickers
          -- show snacks' "large file > 1MB" message (its text, whatever this limit is).
          max_size = 1024 * 1024 * 4, -- 4MB
          max_line_length = 2000,
        },
      },
      sources = {
        -- The pickers that preview files get the line count in the preview title.
        files = { preview = preview_with_line_count },
        grep = { preview = preview_with_line_count },
        grep_word = { preview = preview_with_line_count },
        grep_buffers = { preview = preview_with_line_count },
        -- <leader>ff when a solution is loaded: the solution's files (lua/utils/solution_files.lua). <A-s> or S switch
        -- to the folder view, the files picker. show_project: each row ends with its projects' names, which typing
        -- matches too.
        solution_files = {
          show_project = true,
          -- Projects load after the picker opens, so it often starts with no rows; Snacks closes an empty picker
          -- ("No results") unless this is set, as its own files source does.
          show_empty = true,
          finder = function(opts, ctx)
            return Utils.solution_files.finder(opts, ctx)
          end,
          format = function(item, picker)
            return Utils.solution_files.format(item, picker)
          end,
          preview = preview_with_line_count,
          win = Utils.solution_files.win,
          actions = Utils.solution_files.actions,
        },
        -- g/ and <leader>sw when a solution is loaded: grep in the solution's files only, waiting until every project
        -- is read. Rows as Snacks' grep draws them, no project names. ignored and hidden: the solution lists a file
        -- deliberately, git-ignored (a generated header) or not; transform drops whatever it doesn't list.
        solution_grep = {
          finder = function(opts, ctx)
            return Utils.solution_files.grep_finder(opts, ctx)
          end,
          transform = function(item, ctx)
            return Utils.solution_files.keep(item, ctx)
          end,
          format = "file",
          preview = preview_with_line_count,
          regex = true,
          live = true,
          supports_live = true,
          show_empty = true,
          ignored = true,
          hidden = true,
          win = Utils.solution_files.win,
          actions = Utils.solution_files.actions,
        },
        -- The explorer has a second mode, the solution view (lua/utils/solution_view.lua): S switches. Its finder,
        -- formatter, config hook and actions run Snacks' own in the file view and the solution view's otherwise.
        explorer = {
          ignored = true,
          finder = function(opts, ctx)
            return require("utils.solution_view").finder(opts, ctx)
          end,
          format = function(item, picker)
            return require("utils.solution_view").format(item, picker)
          end,
          config = function(opts)
            return require("utils.solution_view").config(opts)
          end,
          win = {
            list = {
              keys = {
                ["A"] = "explorer_add_dotnet",
                ["S"] = "solution_toggle_mode",
                -- Which solution, when the folder holds several.
                ["gs"] = "solution_choose",
              },
            },
          },
          actions = require("utils.solution_view").actions {
            -- "A" in the explorer: a new .NET item (class, interface, ...) through easy-dotnet, in the folder
            -- under the cursor, then select it.
            explorer_add_dotnet = function(picker)
              local dir = picker:dir()
              require("easy-dotnet").create_new_item(dir, function(item_path)
                local tree = require("snacks.explorer.tree")
                local actions = require("snacks.explorer.actions")
                tree:open(dir)
                tree:refresh(dir)
                actions.update(picker, { target = item_path })
                picker:focus()
              end)
            end,
          },
        },
      },
      win = {
        preview = {
          wo = {
            statuscolumn = "",
          },
        },
      },
    },
    -- When doing `nvim <filename>`, show the file before plugins finish loading.
    quickfile = { enabled = true },
    rename = { enabled = true },
    scratch = { enabled = true },
    scroll = { enabled = true },
    statuscolumn = {
      enabled = true,
      left = { "mark", "sign" },
      right = { "fold", "git" },
      folds = { open = true, git_hl = false },
      git = { patterns = { "GitSign", "MiniDiffSign" } },
      refresh = 50,
    },
    terminal = {
      enabled = true,
      win = {
        keys = {
          nav_h = { "<C-h>", term_nav("h"), desc = "Go to Left Window", expr = true, mode = "t" },
          nav_j = { "<C-j>", term_nav("j"), desc = "Go to Lower Window", expr = true, mode = "t" },
          nav_k = { "<C-k>", term_nav("k"), desc = "Go to Upper Window", expr = true, mode = "t" },
          nav_l = { "<C-l>", term_nav("l"), desc = "Go to Right Window", expr = true, mode = "t" },
        },
      },
    },
    words = { enabled = true },
  },
}
