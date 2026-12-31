-- VSNeo-only keymaps: Neovim keys that run Visual Studio commands. `vsneo` is the API VSNeo provides.
local map = vim.keymap.set

-- VSNeo's own defaults for these send gi/gr to Roslyn. Removed so the gr* family below has no prefix conflict.
for _, k in ipairs { "gi", "gr" } do
  pcall(vim.keymap.del, "n", k)
end

-- VSNeo's which-key popup shows after 450 ms, later than 'timeoutlen', so Neovim had already dropped the keys. Wait
-- for the whole sequence, as which-key does in the terminal.
vim.opt.timeout = false
-- Without this, <leader><Esc> moves the cursor right: the unfinished <Space> runs as a motion.
map({ "n", "x" }, "<Space>", "<Nop>", { desc = "Leader" })

---@param lhs string
---@param command string Visual Studio command name, as in Tools > Options > Keyboard
---@param desc string
---@param record_jump? boolean record the jump in Neovim first, so `''` comes back
local function vsc(lhs, command, desc, record_jump)
  -- Look up `vsneo` when the key is pressed, not now, so this file loads where the API is absent (headless checks).
  map("n", lhs, function()
    if record_jump then
      vsneo.goto_cmd(command)
    else
      vsneo.cmd(command)
    end
  end, { silent = true, desc = desc })
end

-- find: the embedded Seeky picker (Telescope-style, over the native fff
-- engine — built into VSNeo, nothing else to install). Its keys are Visual
-- Studio chords, so they work in every mode and take nothing from nvim:
--   Ctrl+Shift+Alt+O  files          Ctrl+Shift+Alt+,  workspace symbols
--   Ctrl+Shift+Alt+I  live grep      Ctrl+Shift+Alt+B  document outline
--   Ctrl+Shift+Alt+G  grep word/sel  Ctrl+Shift+Alt+M  git modified
--   Ctrl+Shift+Alt+L  current file   Ctrl+Shift+Alt+R  resume last picker
-- (rebind under Tools > Options > Keyboard, Tools.Seeky*). From nvim, the
-- same pickers are :Seeky <mode> [query] and vsneo.seeky(mode, query).
map("n", "<leader>ff", function()
  vsneo.seeky("files")
end, { desc = "Find Files (Seeky)" })
map("n", "gO", function()
  vsneo.seeky("outline")
end, { desc = "Outline (Seeky)" })
map("n", "g/", function()
  vsneo.seeky("grep")
end, { desc = "Grep (Seeky)" })

-- I want gc and gcc to behave the same way in visual studio as it does in vim
-- vim._comment is private (nightly may change it): it is the operator behind Neovim's own gc.
local comment = function()
  return require("vim._comment").operator()
end
map({ "n", "x" }, "gc", comment, { expr = true, desc = "Toggle comment" })
map("n", "gcc", function()
  return comment() .. "_"
end, { expr = true, desc = "Toggle comment line" })

vsc("<C-r>", "Edit.Redo", "Redo Change")

-- buffers / tabs
vsc("<S-L>", "Window.NextTab", "Next tab")
vsc("<S-H>", "Window.PreviousTab", "Previous tab")
vsc("<leader>bn", "Window.NextTab", "Next tab")
vsc("<leader>bp", "Window.PreviousTab", "Previous tab")

-- code
vsc("grn", "Refactor.Rename", "Rename (VS)")
vsc("grf", "Edit.FormatDocument", "Format document")
vsc("gre", "View.ErrorList", "Error list")
vsc("gro", "EditorContextMenus.CodeWindow.ToggleHeaderCodeFile", "Toggle Header/Source Code")
vsc("grO", "EditorContextMenus.CodeWindow.PeekHeaderCodeFile", "Peek Header/Source Code")
vsc("grr", "Edit.FindAllReferences", "References (VS)")
vsc("gri", "Edit.GoToImplementation", "Implementation (VS)")
vsc("gra", "View.QuickActionsForPosition", "Code action (VS)")
vsc("<leader>k", "Edit.PeekDefinition", "Peek Definition")

-- multi-edit: arm the matches of the last search (/ or *), change one with
-- cgn/ciw, and Esc replays the change at every other match
map("n", "<leader>mm", function()
  vsneo.multi_edit()
end, { silent = true, desc = "Multi-edit all search matches" })

-- build
vsc("<leader>bb", "Build.BuildSolution", "Build solution")
vsc("<leader>bs", "Build.BuildSelection", "Build project")
vsc("<leader>bc", "Build.CancelBuild", "Cancel build")
vsc("<leader>be", "View.ErrorList", "Error list")

-- debug: the terminal's <leader>d keys, driving Visual Studio's debugger. Breakpoints and the current line are drawn
-- by Visual Studio. Stepping, continue, restart, stop and breakpoints are Visual Studio's own F-keys, which VSNeo
-- passes through, as in the terminal (lua/plugins/dap/nvim-dap.lua).
vsc("<leader>dB", "Debug.EnableBreakpoint", "Enable/disable breakpoint")
vsc("<leader>dn", "Debug.StartWithoutDebugging", "Run without debugging")
vsc("<leader>dp", "Debug.BreakAll", "Pause")
vsc("<leader>dq", "Debug.QuickWatch", "Quick watch")
vsc("<leader>dw", "Debug.Watch1", "Watch window")
vsc("<leader>dl", "Debug.Locals", "Locals window")
vsc("<leader>dk", "Debug.CallStack", "Call stack")
vsc("<leader>dD", "Debug.Windows.Breakpoints", "Breakpoints window")

-- test: neotest-style keys over the Test Explorer. "In context" is the test,
-- class or file under the cursor.
vsc("<leader>tt", "TestExplorer.RunAllTestsInContext", "Run tests here")
vsc("<leader>td", "TestExplorer.DebugAllTestsInContext", "Debug tests here")
vsc("<leader>tT", "TestExplorer.RunAllTests", "Run all tests")
vsc("<leader>tl", "TestExplorer.RepeatLastRun", "Repeat last run")
vsc("<leader>tf", "TestExplorer.RunFailedTests", "Run failed tests")
vsc("<leader>te", "TestExplorer.ShowTestExplorer", "Test Explorer")

-- git: the Git menu, gitsigns-style keys. Hunk navigation has no command
-- in Visual Studio's editor (only the diff viewer's Diff.NextDifference).
vsc("<leader>gg", "Team.Git.GoToGitChanges", "Git changes")
vsc("<leader>gc", "Team.Git.CommitOrStash", "Commit")
vsc("<leader>gp", "Team.Git.Push", "Push")
vsc("<leader>gP", "Team.Git.Pull", "Pull")
vsc("<leader>gf", "Team.Git.Fetch", "Fetch")
vsc("<leader>gs", "Team.Git.Sync", "Sync")
vsc("<leader>gh", "Team.Git.ViewHistory", "File history")
vsc("<leader>gB", "Team.Git.ManageBranches", "Branches")
vsc("<leader>gd", "Team.Git.CompareWithUnmodified", "Diff with unmodified")
vsc("<leader>gr", "Team.Git.OpenRepository", "Repository window")

-- windows
vsc("<leader>e", "View.SolutionExplorer", "Solution Explorer")

local vsplit = function()
  vsneo.cmd("Window.NewVerticalTabGroup")
end

map("n", "<leader>|", vsplit, { desc = "Vertical split (VS)" })
vim.api.nvim_create_user_command("Vsplit", vsplit, { desc = "Vertical split (VS)" })
vim.cmd([[cnoreabbrev <expr> vsp getcmdtype() == ':' && getcmdline() ==# 'vsp' ? 'Vsplit' : 'vsp']])

-- Accept the completion item with <C-y> as in Vim: claim the key for Neovim in insert mode, then send VS's Tab.
-- :Sethandler is VSNeo's command; it is absent in a headless check.
if vim.fn.exists(":Sethandler") == 2 then
  vim.cmd("Sethandler <C-y> i:vim")
end
map("i", "<C-y>", "<CMD>Vsc Edit.InsertTab<CR>", { desc = "Select Completion Item" })
