---@type vim.lsp.Config
return {
  settings = {
    json = {
      format = {
        enable = true,
      },
      -- fileMatch is a list: jsonls's json.schemas takes string[], and SchemaStore.nvim passes extras through as
      -- written. As a bare string, "*.dsc.json" bound the DSC schema to every JSON file, whose completion then
      -- offered only DSC's properties ($schema, parameters, ...) and none of the file's own keys.
      schemas = require("schemastore").json.schemas {
        extra = {
          {
            description = "CMakePresets",
            fileMatch = { "CMakePresets.json", "CMakeUserPresets.json" },
            name = "CMakePresets.json",
            url = "https://raw.githubusercontent.com/Kitware/CMake/master/Help/manual/presets/schema.json",
          },
          {
            description = "Microsoft Desired State Configuration",
            fileMatch = { "*.dsc.json" },
            name = "*.dsc.json",
            url = "https://raw.githubusercontent.com/PowerShell/DSC/main/schemas/2024/04/config/document.json",
          },
        },
      },
      validate = { enable = true },
    },
  },
}
