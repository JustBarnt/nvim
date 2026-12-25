local autocmd = vim.api.nvim_create_autocmd
local augroup = vim.api.nvim_create_augroup

-- Both hosts: buffer-local text settings that Visual Studio's editor does not override.

autocmd("FileType", {
  group = augroup("barnt/web-keywords", { clear = true }),
  desc = "Treat `-` as a word separator in web files",
  pattern = { "svelte", "css", "html" },
  callback = function()
    vim.opt_local.iskeyword:remove("-")
  end,
})

autocmd("FileType", {
  group = augroup("barnt/svelte-comments", { clear = true }),
  desc = "Comment leaders for svelte",
  pattern = "svelte",
  callback = function()
    vim.opt_local.comments = "s:<!--,m:    ,e:-->,s1:/*,mb:*,ex:*/,://"
    vim.opt_local.formatoptions:append("ro")
  end,
})

-- Terminal only. In VSNeo, Visual Studio owns files, windows and drawing, and its documents fire no BufRead.
if vim.g.vsneo then
  return
end

autocmd({ "VimEnter", "DirChanged", "BufEnter" }, {
  group = augroup("barnt/wezterm", { clear = true }),
  desc = "Tell WezTerm that Neovim is running",
  callback = function()
    Utils.wezterm.set_user_var("IS_NVIM", "true")
  end,
})

autocmd("VimLeavePre", {
  group = augroup("barnt/wezterm_leave", { clear = true }),
  desc = "Tell WezTerm that Neovim has quit",
  callback = function()
    Utils.wezterm.set_user_var("IS_NVIM", "false")
  end,
})

local jira_links = augroup("barnt/jira_links", { clear = true })

autocmd("InsertEnter", {
  group = jira_links,
  desc = "Remember the buffer's state before the insert",
  callback = function(event)
    vim.b[event.buf].jira_tick = vim.api.nvim_buf_get_changedtick(event.buf)
  end,
})

autocmd("InsertLeave", {
  group = jira_links,
  desc = "Link the issue keys typed in Markdown",
  callback = function(event)
    local bo = vim.bo[event.buf]
    -- "acwrite" is what Obsidian's plugin gives a note.
    if bo.filetype ~= "markdown" or (bo.buftype ~= "" and bo.buftype ~= "acwrite") or not bo.modifiable then
      return
    end
    -- Without a change, '[ and '] still mark an earlier one.
    if vim.b[event.buf].jira_tick == vim.api.nvim_buf_get_changedtick(event.buf) then
      return
    end
    local first, last = vim.fn.line("'["), vim.fn.line("']")
    if first > 0 and last >= first then
      Utils.jira.link(event.buf, first, last)
    end
  end,
})

autocmd("TextYankPost", {
  group = augroup("barnt/yank", { clear = true }),
  desc = "Highlight yanked text",
  callback = function()
    vim.hl.hl_op()
  end,
})

autocmd("VimResized", {
  group = augroup("barnt/resize_splits", { clear = true }),
  desc = "Resize splits if the terminal window changes",
  callback = function()
    local current_tab = vim.fn.tabpagenr()
    vim.cmd("tabdo wincmd =")
    vim.cmd("tabnext " .. current_tab)
  end,
})

-- from https://www.reddit.com/r/neovim/comments/1abd2cq/what_are_your_favorite_tricks_using_neovim/
autocmd("BufReadPost", {
  group = augroup("barnt/last_buf_pos", { clear = true }),
  desc = "Open file at the last position it was in buffer",
  command = 'silent! normal! g`"zv',
})

autocmd("FileType", {
  group = augroup("barnt/quickquit", { clear = true }),
  desc = "Quick close out of certain filetypes",
  --stylua: ignore
  pattern = {
    "PlenaryTestPopup", "oil", "checkhealth",
    "dbout", "gitsigns-blame", "grug-far",
    "qf", "startuptime", "tsplayground",
    "help", "lspinfo", "notify",
  },
  callback = function(event)
    if event.match == "help" and vim.bo[event.buf].buftype ~= "help" then
      return
    end
    vim.bo[event.buf].buflisted = false
    vim.schedule(function()
      vim.keymap.set("n", "q", function()
        vim.cmd("close")
        pcall(vim.api.nvim_buf_delete, event.buf, { force = true })
      end, {
        buffer = event.buf,
        silent = true,
        desc = "Quit Buffer",
      })
    end)
  end,
})

autocmd("FileType", {
  group = augroup("barnt/wrapspell", { clear = true }),
  desc = "Wrap, spelling, spell check",
  pattern = { "text", "plaintex", "gitcommit", "markdown" },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.spell = true
    vim.opt_local.breakindent = true
    vim.opt_local.linebreak = true
  end,
})

autocmd("FileType", {
  group = augroup("barnt/json_conceal", { clear = true }),
  desc = "Disable `conceallevel` for json files",
  pattern = { "json", "jsonc", "json5" },
  callback = function()
    vim.opt_local.conceallevel = 0
  end,
})

autocmd("BufWritePre", {
  group = augroup("barnt/auto_create_dir", { clear = true }),
  desc = "Auto create dir when saving a file, in case some intermediate directory does not exist",
  callback = function(event)
    if event.match:match("^%w%w+://") then
      return
    end
    local file = vim.uv.fs_realpath(event.match) or event.match
    vim.fn.mkdir(vim.fn.fnamemodify(file, ":p:h"), "p")
  end,
})

autocmd("FileType", {
  group = augroup("barnt/trouble_qflist", { clear = true }),
  desc = "Show the quickfix list in Trouble",
  pattern = "qf",
  callback = function()
    -- Scheduled: whoever opened the window is still running, and may set the list only after this.
    vim.schedule(function()
      local list = vim.fn.getqflist { winid = 0, context = 0 }
      -- No window for a location list. A number as context is an Overseer task id: its output keeps arriving through
      -- setqflist(), which fires no event Trouble refreshes on, so builds stay in the quickfix window.
      if list.winid == 0 or type(list.context) == "number" or vim.fn.exists(":Trouble") ~= 2 then
        return
      end
      local focus = vim.api.nvim_get_current_win() == list.winid
      vim.cmd("cclose")
      require("trouble").open { mode = "qflist", focus = focus }
      require("trouble").refresh { mode = "qflist" }
    end)
  end,
})

autocmd({ "InsertLeave", "WinEnter" }, {
  group = augroup("barnt/cursorline_active", { clear = true }),
  desc = "Show cursor line only in active window",
  callback = function()
    if vim.w.auto_cursorline then
      vim.wo.cursorline = true
      vim.w.auto_cursorline = nil
    end
  end,
})

autocmd({ "InsertEnter", "WinLeave" }, {
  group = augroup("barnt/cursorline_inactive", { clear = true }),
  desc = "Hide cursor line in inactive windows and in insert mode",
  callback = function()
    if vim.wo.cursorline then
      vim.w.auto_cursorline = true
      vim.wo.cursorline = false
    end
  end,
})

-- Help windows are placed by edgy (lua/plugins/ui/edgy.lua): at the bottom, 20 lines high.
