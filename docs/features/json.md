# JSON

jsonls, the JSON language server, completes and validates JSON against schemas: SchemaStore's catalog, which binds
schemas to well-known file names (`package.json`, `tsconfig.json`, ...), and two extra schemas the config adds. Use it
as it is; add a schema when a file you edit isn't in the catalog.

The terminal only: VSNeo runs no language servers.

Code: the server's settings in `after/lsp/jsonls.lua` and the plugin's entry in `lua/plugins/lsp/schemastore.lua`.

## Schemas

| Files | Schema |
| --- | --- |
| SchemaStore's catalog | Everything it binds by file name |
| `CMakePresets.json`, `CMakeUserPresets.json` | CMake's own, from the `Kitware/CMake` repository on GitHub |
| `*.dsc.json` | Microsoft Desired State Configuration, from the `PowerShell/DSC` repository on GitHub |

jsonls fetches the extra schemas from their URLs. The YAML language server gets SchemaStore too, with the DSC schema for
`*.dsc.yaml` (`after/lsp/yamlls.lua`).

## Adding a schema

Add an entry to `extra` in `after/lsp/jsonls.lua`:

```lua
{
  description = "Order files",
  fileMatch = { "*.order.json" },
  name = "*.order.json",
  url = "https://example.com/schemas/order.json",
},
```

`fileMatch` is a list, even for one pattern. jsonls takes a list there, and SchemaStore passes the extras through as
written: with the bare string `"*.dsc.json"` the DSC schema bound to every JSON file, and completion offered only its
properties (`$schema`, `parameters`, ...) and none of the file's own keys.

## Other settings

- Formatting by jsonls and schema validation are on.
- `conceallevel` is 0 in `json`, `jsonc` and `json5` buffers, so quotes show as they are on disk.
