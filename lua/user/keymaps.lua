-- Keymaps for both hosts. Built-in API only: plugin globals do not exist in VSNeo.
local map = vim.keymap.set

-- Better Indenting
map("v", "<", "<gv", { desc = "Indent left and reselect" })
map("v", ">", ">gv", { desc = "Indent right and reselect" })

-- Better up/down unless we provide a count like `5j` move by visual lines `gj` instead of logical lines
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { desc = "Down", expr = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { desc = "Up", expr = true })

-- Windows. VSNeo maps <C-w>h/j/k/l to move between Visual Studio tab groups, so there these must remap to reach it.
local remap = vim.g.vsneo ~= nil
map("n", "<C-h>", "<C-w>h", { desc = "Focus Left Window", remap = remap })
map("n", "<C-j>", "<C-w>j", { desc = "Focus Lower Window", remap = remap })
map("n", "<C-k>", "<C-w>k", { desc = "Focus Upper Window", remap = remap })
map("n", "<C-l>", "<C-w>l", { desc = "Focus Right Window", remap = remap })

-- Move Lines
map("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move Line Down" })
map("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move Line Up" })

-- Clear search highlight and multicursors (Q, zq), as the default <C-l> does: here <C-l> focuses the right window.
-- A <Cmd> string, not a Lua function: :nohlsearch has no effect from a function (`:h :nohlsearch`).
map(
  "n",
  "<Esc>",
  "<Cmd>nohlsearch<Bar>call nvim_buf_clear_namespace(0, nvim_create_namespace('nvim.multicursor'), 0, -1)<CR><Esc>",
  { desc = "Clear Search Highlight and Multicursors" }
)

-- Saner Searching with `/|?` n -> always search down | N -> always search up
-- https://github.com/mhinz/vim-galore#saner-behavior-of-n-and-n
map("n", "n", "'Nn'[v:searchforward].'zv'", { expr = true, desc = "Next Search Result" })
map("x", "n", "'Nn'[v:searchforward]", { expr = true, desc = "Next Search Result" })
map("o", "n", "'Nn'[v:searchforward]", { expr = true, desc = "Next Search Result" })
map("n", "N", "'nN'[v:searchforward].'zv'", { expr = true, desc = "Prev Search Result" })
map("x", "N", "'nN'[v:searchforward]", { expr = true, desc = "Prev Search Result" })
map("o", "N", "'nN'[v:searchforward]", { expr = true, desc = "Prev Search Result" })

local replace_ns = vim.api.nvim_create_namespace("barnt/replace_word")

--- Replaces every match of the word under the cursor (or the visual selection) in the buffer.
--- While typing the replacement, the length typed so far shows at the end of the cursor line.
local function replace_word()
  local word = vim.fn.expand("<cword>")
  local mode = vim.fn.mode()

  if mode == "v" or mode == "V" then
    local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
    word = table.concat(lines, "\n")
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local cpos = vim.api.nvim_win_get_cursor(0)

  -- One group per prompt, cleared when the prompt closes, so repeated use leaves no autocmds behind.
  local group = vim.api.nvim_create_augroup("barnt/replace_word", { clear = true })
  ---@param typed string
  local function show_count(typed)
    vim.api.nvim_buf_clear_namespace(bufnr, replace_ns, 0, -1)
    vim.api.nvim_buf_set_extmark(bufnr, replace_ns, cpos[1] - 1, 0, {
      virt_text = { { "[" .. #typed .. "]", "Comment" } },
      virt_text_pos = "eol",
    })
  end
  -- The live count is an extmark, and Visual Studio never draws Neovim's extmarks, so VSNeo skips it.
  if not vim.g.vsneo then
    -- vim.ui.input is either Neovim's own prompt, the command line with type "@", or snacks' input, a buffer with
    -- filetype snacks_input. Follow whichever is open.
    vim.api.nvim_create_autocmd("CmdlineChanged", {
      group = group,
      pattern = "@",
      callback = function()
        show_count(vim.fn.getcmdline())
      end,
    })
    vim.api.nvim_create_autocmd("TextChangedI", {
      group = group,
      callback = function()
        if vim.bo.filetype == "snacks_input" then
          show_count(vim.api.nvim_get_current_line())
        end
      end,
    })
  end

  vim.ui.input({ prompt = string.format("Replace: %s [%d]: ", word, #word) }, function(input)
    vim.api.nvim_clear_autocmds { group = group }
    vim.api.nvim_buf_clear_namespace(bufnr, replace_ns, 0, -1)
    if not input or #input == 0 then
      return
    end
    local pattern = "\\V" .. vim.fn.escape(word, "\\#"):gsub("\n", "\\n")
    vim.cmd(string.format("%%s#%s#%s#g", pattern, vim.fn.escape(input, "\\#&~")))
    cpos[1] = math.min(cpos[1], vim.api.nvim_buf_line_count(bufnr))
    vim.api.nvim_win_set_cursor(0, cpos)
  end)
end

map({ "n", "x" }, "<leader>rw", replace_word, { desc = "Replace `<cword>` or visual selection in buffer" })
