-- Git keys: hunk motions that leave diff mode's ]c and [c alone, and the gitsigns keys set per buffer.

---@class utils.git
local M = {}

--- A hunk motion: the next or previous hunk, except in diff mode, where Vim's own ]c / [c move between changes.
--- main had these reversed (`]c` went to the previous hunk) and on ]c/[c, which step 3 gave to Treesitter class
--- moves. SVN buffers pass mini.diff's motion as `nav` (lua/utils/svn.lua).
---@param direction "next"|"prev"
---@param nav? fun(direction: "next"|"prev") moves to the hunk; gitsigns' nav_hunk when nil
---@return fun()
function M.hunk_motion(direction, nav)
  return function()
    if vim.wo.diff then
      vim.cmd.normal { direction == "next" and "]c" or "[c", bang = true }
    else
      (nav or require("gitsigns").nav_hunk)(direction)
    end
  end
end

--- Gitsigns keys for one buffer, set when gitsigns attaches.
---@param buffer integer
function M.gitsigns_on_attach(buffer)
  local gitsigns = require("gitsigns")
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = buffer, desc = desc })
  end

  -- Navigation
  map("n", "]h", M.hunk_motion("next"), "Next Hunk")
  map("n", "[h", M.hunk_motion("prev"), "Previous Hunk")

  -- Actions
  map("n", "<leader>hs", gitsigns.stage_hunk, "Stage Hunk")
  map("n", "<leader>hr", gitsigns.reset_hunk, "Reset Hunk")
  map("v", "<leader>hs", function()
    gitsigns.stage_hunk { vim.fn.line("."), vim.fn.line("v") }
  end, "Stage Hunk (Visual)")
  map("v", "<leader>hr", function()
    gitsigns.reset_hunk { vim.fn.line("."), vim.fn.line("v") }
  end, "Reset Hunk (Visual)")
  map("n", "<leader>hS", gitsigns.stage_buffer, "Stage Buffer")
  map("n", "<leader>hR", gitsigns.reset_buffer, "Reset Buffer")
  map("n", "<leader>hp", gitsigns.preview_hunk, "Preview Hunk")
  map("n", "<leader>hi", gitsigns.preview_hunk_inline, "Preview Hunk (Inline)")
  -- main mapped <leader>hd twice; the second (diff against ~) hid the first. It now has its own key.
  map("n", "<leader>hd", gitsigns.diffthis, "Diff This")
  map("n", "<leader>hD", function()
    gitsigns.diffthis("~")
  end, "Diff This (Last Commit)")
  map("n", "<leader>hb", function()
    gitsigns.blame_line { full = true }
  end, "Blame Line")

  -- Quickfix
  map("n", "<leader>hQ", function()
    gitsigns.setqflist("all")
  end, "All Hunks to Quickfix")
  map("n", "<leader>hq", gitsigns.setqflist, "Buffer Hunks to Quickfix")

  -- Toggles
  map("n", "<leader>ugb", gitsigns.toggle_current_line_blame, "Toggle: Current Line Blame (GitSigns)")
  map("n", "<leader>ugw", gitsigns.toggle_word_diff, "Toggle: Word Diff (GitSigns)")

  -- Text object
  map({ "o", "x" }, "ih", gitsigns.select_hunk, "Inner Hunk")
end

return M
