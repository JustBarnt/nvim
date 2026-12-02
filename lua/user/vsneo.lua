-- VSNeo-only settings. Every option is listed in VSNeo's docs/options.md.

vim.g.vsneo_syntax = 1
vim.cmd("syntax on")
vim.g.vsneo_preset = "tokyo_night"

vim.g.vsneo_mode_line = true
vim.g.vsneo_mode_line_opacity = 0.12

vim.g.vsneo_cursor_vfx_mode = { "wireframe" }

-- Workaround until VSNeo uses Visual Studio's document type for the filetype: an unnamed buffer with PHP in it
-- gets no filetype.
vim.api.nvim_create_autocmd("BufEnter", {
  group = vim.api.nvim_create_augroup("barnt/vsneo_unnamed_php", { clear = true }),
  desc = "Set filetype php on unnamed buffers that contain PHP",
  callback = function(args)
    local buf = args.buf
    if vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].filetype ~= "" then
      return
    end
    local is_php = vim.api.nvim_buf_call(buf, function()
      return vim.fn.search([[<?php\|<?=]], "nw") > 0
    end)
    if is_php then
      vim.bo[buf].filetype = "php"
    end
  end,
})
