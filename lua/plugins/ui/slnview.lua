-- Visual Studio solutions: the explorer's solution view, and <leader>ff, g/ and <leader>sw over the solution's files
-- (D:/Personal/Github/slnview.nvim, :h slnview). Terminal only: no vsneo = true. Its Snacks sources are merged in
-- plugins/ui/snacks.lua, which depends on it, and the keys are there with the other pickers'. lua/utils/vcxproj.lua
-- and clangd.lua read solutions through require("slnview").
return {
  "justbarnt/slnview.nvim",
  dev = true,
  -- Its plugin/ file requires nothing, and clangd may ask for a solution's projects from the first file on.
  lazy = false,
}
