-- Terminal-only keymaps. Keys that call a plugin live in that plugin's spec.
local map = vim.keymap.set

map("n", "<leader>-", "<C-w>s", { desc = "Split Window Below" })
map("n", "<leader>|", "<C-w>v", { desc = "Split Window Right" })

-- Lazy
map("n", "<leader>l", "<CMD>Lazy<CR>", { desc = "Lazy" })

-- Focus mode (lua/utils/focus.lua): on by default, this turns it off and on everywhere.
map("n", "<leader>uf", function()
  Utils.focus.toggle()
end, { desc = "Toggle: Focus Mode" })

-- The cheat sheet (lua/utils/cheatsheet.lua): every key with a description, on a card per which-key group.
map("n", "<leader>sk", function()
  Utils.cheatsheet.toggle()
end, { desc = "Keymaps Cheat Sheet" })

-- Buffer navigation: <S-h>/<S-l> are bufferline's (lua/plugins/ui/bufferline.lua), to follow its tab order.
map("n", "<leader>bD", "<CMD>bd<CR>", { desc = "Delete Buffer and Window" })

map("n", "<leader>Rn", function()
  local session = vim.fn.stdpath("state") .. "/restart_session.vim"
  vim.cmd("mksession! " .. vim.fn.fnameescape(session))
  vim.cmd("restart source " .. vim.fn.fnameescape(session))
end, { desc = "Restart Neovim" })
