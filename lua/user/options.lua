vim.g.markdown_folding = 1

-- Nushell has no input redirection, which Neovim's default shell settings rely on. Utils.exe: the PATH search costs
-- about 20 ms at every start otherwise.
if not vim.g.vsneo and Utils.exe.has("nu") then
  require("user.shell")
end

-- NOTE: vim.o vs vim.opt
--       vim.o only allows passing simple types like ints, booleans, or string.
--       vim.opt allows passing rich objects like tables

local opt = vim.opt

-- Clipboard and Mouse
opt.clipboard = "unnamedplus"
opt.mouse = not vim.g.vsneo and "a" or "nvi"

-- Command Line and Messages
opt.cmdheight = not vim.g.vsneo and 1 or 0
opt.inccommand = "split"

-- Completion
opt.completeopt = { "menuone", "popup", "noselect" }
opt.pumblend = 10
opt.pumheight = 10

-- Cursor and Visual Indicators
opt.colorcolumn = "120"
opt.cursorline = true
opt.guicursor = { "n-v-c:block", "i-ci-ve:hor20", "r-cr:hor20" }
opt.list = true
opt.listchars = { space = "⋅", trail = "⋅", tab = "  ↦" }
opt.number = not vim.g.vsneo and true or false
opt.relativenumber = not vim.g.vsneo and true or false
opt.signcolumn = "yes"
-- Debugger, sign, number, fold or git (lua/utils/statuscolumn.lua). Not in VSNeo, which shows no line numbers.
if not vim.g.vsneo then
  Utils.statuscolumn.setup()
end

-- Diff
opt.diffopt = "internal,filler,closeoff,algorithm:patience,indent-heuristic,inline:char,linematch:40"

-- Folding
vim.opt.fillchars = {
  foldopen = "",
  foldclose = "",
  fold = " ",
  foldsep = " ",
  diff = "╱",
  eob = " ",
}

-- Folding
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99

-- Formatting
opt.formatoptions = "jcroqlnt"

-- Indentation
opt.cindent = false
opt.cinoptions = { "g2", "h2" }
opt.autoindent = true
opt.expandtab = true
opt.shiftround = true
opt.shiftwidth = 2
opt.smartindent = true
opt.tabstop = 2

-- Navigation and Scrolling
if not vim.g.vsneo then
  opt.jumpoptions:append("view,stack")
  opt.scrolloff = 4
  opt.sidescrolloff = 8
  opt.smoothscroll = true
end

-- Search
opt.grepformat = "%f:%l:%c:%m"
opt.grepprg = "rg --vimgrep --smart-case"
opt.ignorecase = true
opt.smartcase = true

-- Sessions
opt.sessionoptions = { "buffers", "curdir", "tabpages", "winsize", "help", "globals", "skiprtp", "folds" }

-- Spelling
opt.spelllang = { "en" }

-- Splits and Windows
opt.helpheight = math.ceil((vim.o.lines - 1) * 0.25)
opt.splitbelow = true
opt.splitkeep = "screen"
opt.splitright = true
opt.winminwidth = 5

-- Text Display
opt.conceallevel = 2
opt.linebreak = true
opt.wrap = false

-- Timing
opt.timeoutlen = 300
opt.updatetime = 300
-- Treesitter's background parse gives up for good once it has used 'redrawtime' in total (LanguageTree:_async_parse
-- in runtime/lua/vim/treesitter/languagetree.lua), and the file then stays unhighlighted: a 10 MB XML file needs about
-- 5 s, the default is 2 s. It parses in 3 ms slices, so the extra time doesn't block the screen. Also the per-redraw
-- limit for regex syntax and 'hlsearch', where a pathological pattern can now hold a redraw up to 10 s.
opt.redrawtime = 10000

-- UI and Appearance
-- 3 in both hosts: VSNeo draws a statusline under each Visual Studio editor only when laststatus is 2.
opt.laststatus = 3
-- Terminal only, so VSNeo never draws this statusline in Visual Studio.
if not vim.g.vsneo then
  opt.statusline = "%{%v:lua.require'utils.statusline'.render()%}"
  require("utils.statusline").setup()
end
opt.ruler = false
opt.showmode = false
opt.termguicolors = true

-- Undo and History
-- The backup 'writebackup' makes while a file is written goes to the state folder only, which Neovim creates when
-- missing. The default starts with ".", so `<file>~` appeared beside the file for a moment: Obsidian and its Sync see
-- it in the vault.
opt.backupdir = vim.fn.stdpath("state") .. "/backup//"
opt.undofile = true
opt.undolevels = 10000

-- Miscellaneous
opt.autowrite = false
opt.maxmempattern = 10000
opt.virtualedit = "block"
opt.wildmode = { "longest:full", "full" }
opt.wildoptions = { "fuzzy", "pum", "tagfile" }

opt.shortmess:append { W = true, I = false, c = true, C = true }
opt.isfname:append("@-@")
opt.iskeyword:append("-")
opt.whichwrap:append("<,>,[,],h,l")
-- vim.o, not vim.opt: an Option object is always truthy, so `opt.wrap and ...` turned breakindent on regardless.
opt.breakindent = vim.o.wrap

opt.winborder = "rounded"

opt.messagesopt:append("timeout:5000")
