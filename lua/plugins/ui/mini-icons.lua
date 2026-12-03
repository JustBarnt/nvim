-- File icons, and a stand-in for nvim-web-devicons so plugins that ask for it get mini.icons' icons.
return {
  {
    "nvim-mini/mini.icons",
    priority = 1000,
    lazy = false,
    config = function()
      require("mini.icons").setup {
        style = "glyph",
        file = {
          ["artisan"] = { glyph = "", hl = "MiniIconsRed" },
          [".axaml"] = { glyph = "󰙳", hl = "MiniIconsGreen" },
          [".xaml"] = { glyph = "󰙳", hl = "MiniIconsGreen" },
          [".keep"] = { glyph = "󰊢", hl = "MiniIconsGrey" },
          [".eslintrc.js"] = { glyph = "󰱺", hl = "MiniIconsYellow" },
          [".node-version"] = { glyph = " ", hl = "MiniIconsGreen" },
          [".yarnrc.yml"] = { glyph = "", hl = "MiniIconsBlue" },
          ["eslint.config.js"] = { glyph = "󰱺 ", hl = "MiniIconsYellow" },
          ["package.json"] = { glyph = " ", hl = "MiniIconsGreen" },
          ["tsconfig.json"] = { glyph = " ", hl = "MiniIconsAzure" },
          ["tsconfig.build.json"] = { glyph = " ", hl = "MiniIconsAzure" },
          ["yarn.lock"] = { glyph = "", hl = "MiniIconsBlue" },
          ["composer.lock"] = { glyph = "", hl = "MiniIconsPurple" },
        },
        filetype = {
          axaml = { glyph = "󰙳 ", hl = "MiniIconsGreen" },
          xaml = { glyph = "󰙳 ", hl = "MiniIconsGreen" },
        },
      }
      MiniIcons.mock_nvim_web_devicons()
    end,
  },
}
