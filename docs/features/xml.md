# XML

lemminx, the XML language server, completes and validates XML against schemas. The config finds the schemas the way
Visual Studio does, by matching a document's `xmlns` against the `targetNamespace` of every schema it knows, so a
project file or a manifest gets completion and hover with no `xsi:schemaLocation`.

The terminal only: in VSNeo, Visual Studio's own XML editor does this. `:XmlSchemaAdd` and `:XmlSchemas` exist in the
terminal only.

Code: [`utils.xml`](../api/xml.md) (`lua/utils/xml.lua`) and the server's settings in `after/lsp/lemminx.lua`.

## Commands

| Command | What it does |
| --- | --- |
| `:XmlSchemaAdd {folder}` | Use the schemas in the folder, where they are |
| `:XmlSchemaAdd {file}` | Copy the schema into the personal folder |
| `:XmlSchemaAdd {url}` | Download the schema into the personal folder |
| `:XmlSchemas` | List the schema folders, and choose again between schemas of one namespace |

A folder is used in place, so the files a schema includes by relative path keep working; a file that includes others
says so, and to add its folder instead. A URL is fetched with PowerShell. `:XmlSchemaAdd` rebuilds the catalog
and restarts lemminx, so the schema applies to the open files at once.

```vim
:XmlSchemaAdd D:\src\app\schemas
:XmlSchemaAdd https://example.com/schemas/order.xsd
```

## Where schemas come from

Every `.xsd` under these folders, ten levels deep, is read for its `targetNamespace` and its `xs:include`s. Only the
first 16 KB is read, where both sit:

1. Visual Studio's schema cache, `Xml\Schemas` in the newest install vswhere finds, with any edition.
2. The personal folder, `xml\schemas` in Neovim's data folder: schemas kept per machine, outside the
   repository.
3. The folders added with `:XmlSchemaAdd`.

A schema without a `targetNamespace` is skipped: only a file association binds those, as in Visual Studio.

## The catalog

lemminx reads OASIS catalogs, not Visual Studio's cache. Each time lemminx starts, the config writes
`lemminx\catalog.xml` in Neovim's cache folder: one `<uri name="namespace" uri="file"/>` for each namespace, sorted so
a rebuild with the same schemas writes the same file. Edits there are overwritten.

For what a generated catalog can't say (DTD public ids, overrides) write your own: `xml\catalog.xml` under
`$XDG_CONFIG_HOME`, else under `~\.config`. lemminx reads it after the generated one when it exists.

Three namespaces are fixed: XSLT stylesheets, 1.0 ones too, get the XSLT 2.0 schema, which lemminx doesn't bind to
them by itself; `XMLSchema` and the `xml` namespace are lemminx's own.

XSLT stylesheets are validated against that schema: a wrong attribute, a missing required one, or an unknown XSL
element where XSL elements go is an error. Inside literal output elements (`<html>`, `<body>`) the schema is loose, so
a misspelled XSL element there passes. XSLT 3.0-only elements (`xsl:iterate`, `xsl:try`, `xsl:map`) are errors and
aren't completed: the XSLT 3.0 schema needs XSD 1.1, which lemminx can't read, so it validates nothing with it and
reports "There are '84' errors in schema-for-xslt30.xsd" instead. Visual Studio validates XSLT 1.0 only. Hover shows
nothing on XSL elements, as the W3C schemas carry no documentation. lemminx downloads the schema from w3.org the
first time a stylesheet opens and keeps it in `~\.lemminx\cache`.

## Two schemas, one namespace

Several files of one namespace are often one schema split up: MSBuild's `Microsoft.Build.xsd` includes
`Microsoft.Build.Core.xsd`. A file another one includes is dropped first. When more than one remains:

1. The choice saved for the namespace wins.
2. Else the first by path is used, and the namespace counts as a conflict.

A conflict is asked about when you open a document that declares the namespace (in its first 200 lines), once per
session: a picker lists the files. Cancelling saves nothing, the first one stays in use, and the question comes back
next session. Visual Studio's cache alone has a few conflicts, for schemas you may never open, so nothing is asked at
start. `:XmlSchemas` asks about all of them.

## MSBuild files

`.vcxproj`, `.vcxproj.filters`, `.vcxitems`, `.csproj`, `.vbproj`, `.fsproj`, `.proj`, `.props` and `.targets` keep
their schema for completion and hover, without schema validation: any element name in them is a property or an item
type, and `Condition` goes on any of them, which the schema can't say. Validating reported `IntDir` and
`VCProjectVersion` as invalid, which Visual Studio doesn't. The two filters lemminx has by default (`.exsd`, Eclipse
files) stay.

## What it remembers

In Neovim's state folder, `xml-schemas.json`: the folders added with `:XmlSchemaAdd`, and the schema chosen per
namespace. A missing or damaged file reads as empty: the choices are lost, lemminx still starts.

```vim
:execute 'edit' stdpath('state') .. '/xml-schemas.json'
```

## Settings

Values on the module, set from Lua before lemminx starts.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.xml.fixed` | XSLT, XMLSchema, `xml` | Namespaces whose schema is set here; `false` keeps a namespace out of the catalog, as lemminx has its own |
| `utils.xml.msbuild_pattern` | The MSBuild extensions above | Files that keep their schema but skip schema validation |

```lua
-- XSLT then takes its schema from the folders above, like any other namespace.
require("utils.xml").fixed["http://www.w3.org/1999/XSL/Transform"] = nil
```
