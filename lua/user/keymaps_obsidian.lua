-- Keys for Obsidian's Vim Motions plugin, which starts Neovim through obsidian-host.lua (vim.g.obsidian is set).
-- Each key runs an Obsidian command by id. Loaded after user/keymaps.lua, so what clashes with the vault is fixed here.
-- :Ob versus :ob: the plugin's docs write both; which one runs these ids is unverified in the app.
---@type { [1]: string, [2]: string, [3]: string }[] lhs, Obsidian command id, description
local keys = {
  { "<leader>h", "quickadd:choice:open-home", "Home" },
  { "<leader>dd", "daily-notes", "Today's daily note" },
  { "<leader>dp", "daily-notes:goto-prev", "Previous daily note" },
  { "<leader>dn", "daily-notes:goto-next", "Next daily note" },
  { "<leader>df", "obsidian-rollover-daily-todos:obsidian-rollover-daily-todos-rollover", "Pull tasks forward" },
  { "<leader>du", "obsidian-rollover-daily-todos:obsidian-rollover-daily-todos-undo", "Undo pull forward" },
  { "<leader>j", "quickadd:choice:open-journal", "Journal" },
  { "<leader>r", "quickadd:choice:add-reading", "Read later" },
  { "<leader>n", "quickadd:choice:new-note", "New note" },
  { "<leader>at", "quickadd:choice:cap-task", "Add work task" },
  { "<leader>ab", "quickadd:choice:cap-blocking", "Add blocking task" },
  { "<leader>af", "quickadd:choice:cap-due", "Add task with a due date" },
  { "<leader>ap", "quickadd:choice:cap-personal", "Add personal task" },
  { "<leader>ad", "quickadd:choice:cap-detour", "Add detour" },
  { "<leader>td", "obsidian-tasks-plugin:edit-task", "Edit task" },
  { "<leader>tx", "obsidian-tasks-plugin:toggle-done", "Toggle task done" },
  { "<leader>ff", "switcher:open", "Quick switcher" },
  { "<leader>fg", "global-search:open", "Search vault" },
  { "<leader>ft", "obsidian-tasks-plugin:quick-search", "Search tasks" },
  { "<leader>fb", "backlink:open", "Backlinks" },
  { "<leader>p", "command-palette:open", "Command palette" },
  { "gf", "editor:follow-link", "Follow link" },
  -- bufferline's keys in the terminal; unchecked ids, :Ob with no argument lists the real ones.
  { "<S-h>", "workspace:previous-tab", "Previous tab" },
  { "<S-l>", "workspace:next-tab", "Next tab" },
}

-- which-key names its groups from Utils.ui.key_groups, the terminal's meanings (<leader>d is Debug there).
---@type table[]
local groups = {
  { "<leader>a", group = "Add task" },
  { "<leader>d", group = "Daily notes" },
  { "<leader>f", group = "Find" },
  { "<leader>t", group = "Tasks" },
}

local function apply()
  -- Only makes the lone Space r (read later) wait for 'timeoutlen'.
  pcall(vim.keymap.del, { "n", "x" }, "<leader>rw")
  for _, key in ipairs(keys) do
    vim.keymap.set("n", key[1], function()
      vim.cmd("Ob " .. key[2])
    end, { desc = key[3] })
  end
end

apply()
-- Again after lazy.nvim loads its VeryLazy plugins: one that maps a key above when it loads (which-key did with
-- <leader>?) would otherwise replace ours.
vim.api.nvim_create_autocmd("User", {
  pattern = "VeryLazy",
  once = true,
  callback = function()
    apply()
    -- which-key's setup loads its spec in a vim.schedule, and the last spec added wins: scheduling this too puts the
    -- names after the terminal's. A missing which-key is not an error here.
    vim.schedule(function()
      pcall(function()
        require("which-key").add(groups)
      end)
    end)
  end,
})

-- Not a key, but the host's only other setting. The plugin gives every buffer its own 'textwidth' (80 by default), and
-- the 't' and 'c' flags would split lines at it while you type, inside a bullet too. The FileType autocmd runs after
-- Neovim's Markdown ftplugin, which adds both flags back for the buffer.
vim.api.nvim_create_autocmd("FileType", {
  desc = "No hard wrap in the Obsidian host",
  callback = function()
    vim.opt_local.formatoptions:remove { "t", "c" }
  end,
})
