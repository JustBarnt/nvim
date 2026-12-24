-- Focus mode: fades the code outside the data flow of the value under the cursor (D:/Personal/Github/throughline.nvim,
-- :h throughline). Terminal only: no vsneo = true, as Visual Studio draws the text. <leader>uf is mapped in
-- user/keymaps_terminal.lua.
return {
  "justbarnt/throughline.nvim",
  dev = true,
  -- Its plugin/ file requires nothing, and its autocmds must be in place before the first file is read.
  lazy = false,
}
