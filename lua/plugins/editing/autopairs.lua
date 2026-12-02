-- Terminal only: in VSNeo, insert-mode typing goes to Visual Studio, which pairs brackets itself.
return {
  "windwp/nvim-autopairs",
  event = "InsertEnter",
  opts = {},
}
