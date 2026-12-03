-- Terminal-only keymaps. Keys that call a plugin live in that plugin's spec.
local map = vim.keymap.set

map("n", "<leader>-", "<C-w>s", { desc = "Split Window Below" })
map("n", "<leader>|", "<C-w>v", { desc = "Split Window Right" })

-- Lazy
map("n", "<leader>l", "<CMD>Lazy<CR>", { desc = "Lazy" })

-- Buffer navigation
map("n", "<S-h>", "<CMD>bprevious<CR>", { desc = "Previous Buffer" })
map("n", "<S-l>", "<CMD>bnext<CR>", { desc = "Next Buffer" })
map("n", "<leader>bD", "<CMD>bd<CR>", { desc = "Delete Buffer and Window" })

map("n", "<leader>Rn", function()
  local session = vim.fn.stdpath("state") .. "/restart_session.vim"
  vim.cmd("mksession! " .. vim.fn.fnameescape(session))
  vim.cmd("restart source " .. vim.fn.fnameescape(session))
end, { desc = "Restart Neovim" })
