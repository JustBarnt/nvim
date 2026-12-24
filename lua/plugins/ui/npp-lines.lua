-- Notepad++ line numbers in .log files (D:/Personal/Github/npp-lines.nvim, :h npplines). Terminal only: no
-- vsneo = true. The keys are this config's choice, mapped in each log as the plugin indexes it.
return {
  "justbarnt/npp-lines.nvim",
  dev = true,
  -- Its plugin/ file requires nothing, and must be in place before the first file is read.
  lazy = false,
  init = function()
    vim.api.nvim_create_autocmd("User", {
      group = vim.api.nvim_create_augroup("barnt/npp_lines_keys", { clear = true }),
      pattern = "NppLinesAttach",
      desc = "Notepad++ line keys in an indexed log",
      callback = function(ev)
        vim.keymap.set(
          "n",
          "gL",
          "<Plug>(NppLineGoto)",
          { buffer = ev.data.buf, desc = "Go to Notepad++ Line (count)" }
        )
        vim.keymap.set(
          "n",
          "<leader>j",
          "<Plug>(NppLinePrompt)",
          { buffer = ev.data.buf, desc = "Jump to Notepad++ Line" }
        )
      end,
    })
  end,
}
