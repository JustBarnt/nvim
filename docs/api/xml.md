# `utils.xml`

XML schemas for lemminx, found the way Visual Studio finds them: by matching a document's namespace (xmlns) against the targetNamespace of every schema it knows. Visual Studio keeps its schemas in a cache folder (Xml\Schemas in its install); lemminx instead reads OASIS catalogs. So the schemas of Visual Studio's cache and of your own folders are written into a generated catalog, one \<uri name="namespace" uri="file"/> entry per namespace, rebuilt each time lemminx starts (after/lsp/lemminx.lua). https://learn.microsoft.com/en-us/visualstudio/xml-tools/schema-cache https://github.com/redhat-developer/vscode-xml/blob/main/docs/Validation.md (XML catalog with XSD)

Source: `lua/utils/xml.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `personal_dir`

`xml.personal_dir()`

Company and customer schemas: per machine, outside the dotfiles repo, since customer schemas aren't Brent's to publish.

- Returns `string`

Defined at line 31.

### `user_catalog`

`xml.user_catalog()`

Hand-written catalog for what the generated one can't do (DTD public ids, overrides), kept in the dotfiles repo.

- Returns `string`

Defined at line 37.

### `catalog_path`

`xml.catalog_path()`

Where the generated catalog goes.

- Returns `string`

Defined at line 44.

### `state_path`

`xml.state_path()`

Extra schema folders and the choices made between schemas of one namespace.

- Returns `string`

Defined at line 50.

### `read_state`

`xml.read_state(path)`

The saved state (folders added with :XmlSchemaAdd, and the schema picked per namespace when two claim it), always with both tables: a missing or damaged file reads as empty and costs the choices, never lemminx's start.

| Parameter | Type | Description |
| --- | --- | --- |
| `path?` | `string` | the state file; the tests pass their own |

- Returns `utils.xml.State`

Defined at line 62.

### `write_state`

`xml.write_state(state, path)`

Saves the state. Read before each change and written straight after (adding a folder, answering a conflict), so the file always holds every choice made so far.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.xml.State` |  |
| `path?` | `string` | the state file; the tests pass their own |

Defined at line 79.

### `vs_schema_dir`

`xml.vs_schema_dir()`

Visual Studio's schema cache, from the newest install of any edition (found with vswhere, cached). Every Visual Studio has it, with or without the C++ tools.

- Returns `string?`

Defined at line 91.

### `schema_dirs`

`xml.schema_dirs(state)`

Every schema folder: Visual Studio's cache, the personal folder, and the folders added with :XmlSchemaAdd.

| Parameter | Type | Description |
| --- | --- | --- |
| `state` | `utils.xml.State` |  |

- Returns `string[]`

Defined at line 111.

### `read_schema`

`xml.read_schema(path)`

The targetNamespace and includes of one schema; nil when it has no targetNamespace (only a file association can bind those, as in Visual Studio).

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `utils.xml.Schema?`

Defined at line 137.

### `scan`

`xml.scan(dirs)`

Every schema (.xsd) under the folders, each read for its targetNamespace and includes. Ten levels deep: schema folders are shallow, and the limit keeps a folder added by mistake (a drive's root) from walking the whole disk. Files that aren't schemas, or have no namespace, are skipped by M.read_schema.

| Parameter | Type | Description |
| --- | --- | --- |
| `dirs` | `string[]` |  |

- Returns `utils.xml.Schema[]`

Defined at line 162.

### `pick`

`xml.pick(schemas, choices)`

One schema per namespace. Several files of one namespace are often one schema split up (MSBuild's Microsoft.Build.xsd includes Microsoft.Build.Core.xsd), so a file another of them includes is dropped first. What is left with more than one file takes the saved choice, else the first by path, and is reported as a conflict.

| Parameter | Type | Description |
| --- | --- | --- |
| `schemas` | `utils.xml.Schema[]` |  |
| `choices` | `table<string, string>` |  |

- Returns `table<string, string>`: picked namespace to path
- Returns `utils.xml.Conflict[]`: conflicts

Defined at line 187.

### `catalog_lines`

`xml.catalog_lines(picked)`

An OASIS catalog with one uri entry per namespace, sorted so a rebuild with the same schemas writes the same file.

| Parameter | Type | Description |
| --- | --- | --- |
| `picked` | `table<string, string>` |  |

- Returns `string[]`

Defined at line 248.

### `build`

`xml.build(opts)`

Scans the schema folders and writes the catalog.

| Parameter | Type | Description |
| --- | --- | --- |
| `opts?` | `utils.xml.BuildOpts` |  |

- Returns `{ catalog: string, count: integer, conflicts: utils.xml.Conflict[] }`

Defined at line 273.

### `validation_filters`

`xml.validation_filters()`

lemminx's xml.validation.filters. MSBuild files keep their schema for completion and hover, without schema validation: any element name is a property or an item type and Condition goes on any of them, which the schema can't say (19 errors in its own Microsoft.Build.CommonTypes.xsd, and VCProjectVersion, IntDir, Text all reported as invalid). Visual Studio reports none of these either. The first two filters are lemminx's defaults (vscode-xml docs/Validation.md), repeated because its docs don't say whether a list replaces them.

- Returns `table[]`

Defined at line 292.

### `catalogs`

`xml.catalogs()`

lemminx's xml.catalogs: the generated catalog, then the hand-written one when it exists.

- Returns `string[]`

Defined at line 302.

### `restart_lemminx`

`xml.restart_lemminx()`

Restarts lemminx if it runs, so it reads the rebuilt catalog (it caches grammars).

Defined at line 311.

### `ask`

`xml.ask(conflicts, on_done)`

Asks which schema each namespace in `conflicts` uses, one picker after another, saves the answers and rebuilds.

| Parameter | Type | Description |
| --- | --- | --- |
| `conflicts` | `utils.xml.Conflict[]` |  |
| `on_done?` | `fun()` |  |

Defined at line 320.

### `on_lemminx_start`

`xml.on_lemminx_start()`

before_init for lemminx: rebuild the catalog on every start. Conflicts are asked about later, when a document uses one (check_buffer): Visual Studio's cache alone has a few, for schemas you may never open.

Defined at line 356.

### `namespaces`

`xml.namespaces(buf)`

The namespaces a document declares (xmlns and xmlns:prefix), from its first lines.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

- Returns `string[]`

Defined at line 366.

### `check_buffer`

`xml.check_buffer(buf)`

on_attach for lemminx: asks which schema to use for each namespace the document declares that has more than one, once per session.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 380.

### `add`

`xml.add(arg)`

:XmlSchemaAdd {file, folder or URL}. A folder is used in place, so the files a schema includes by relative path keep working; a file is copied into the personal folder; a URL is downloaded there (with PowerShell, not curl, which AVG blocks at work).

| Parameter | Type | Description |
| --- | --- | --- |
| `arg` | `string` |  |

Defined at line 399.

### `show`

`xml.show()`

:XmlSchemas: the schema folders and the namespaces with more than one schema, to choose again.

Defined at line 453.

## Internal functions

### `key`

`key(path)`

Paths compare without case and with one kind of slash, as Windows does.

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |

- Returns `string`

Defined at line 129.

### `attr`

`attr(s)`

Text made safe inside a catalog's attribute: a schema path or namespace with & or a quote would otherwise break the catalog, and lemminx would then load none of it.

| Parameter | Type | Description |
| --- | --- | --- |
| `s` | `string` |  |

- Returns `string`

Defined at line 241.

## Settings and values

### `fixed`

Namespaces whose schema is fixed here instead of taken from the folders. XSL: lemminx binds no XSLT schema to a stylesheet by itself (tested: no completion in an .xsl file), and downloads the one bound here once into ~/.lemminx/cache. The XSLT 2.0 schema, which covers 1.0 stylesheets too: the 3.0 one is XSD 1.1, which lemminx's validator can't read (tested 2026-12-08: "There are '84' errors in schema-for-xslt30.xsd" on every stylesheet and nothing validated; with 2.0, a wrong attribute is an error). 3.0-only elements (xsl:iterate, xsl:try) are errors under 2.0. Visual Studio's xslt.xsd is 1.0 only. XMLSchema and the xml namespace are lemminx's own (its XSD support).

Defined at line 22.

### `msbuild_pattern`

MSBuild's project files: what Visual Studio's Microsoft.Build.xsd (in its schema cache, so in the catalog) describes.

Defined at line 284.

## Types

### `utils.xml`

Defined at line 10.

### `utils.xml.State`

| Field | Type | Description |
| --- | --- | --- |
| `dirs` | `string[]` | schema folders added with :XmlSchemaAdd |
| `choices` | `table<string, string>` | namespace to the schema picked for it |

Defined at line 57.

### `utils.xml.Schema`

| Field | Type | Description |
| --- | --- | --- |
| `path` | `string` |  |
| `ns` | `string` | targetNamespace |
| `includes` | `string[]` | schemas it pulls in with xs:include (same namespace), as keys (see key) |

Defined at line 125.

### `utils.xml.Conflict`

| Field | Type | Description |
| --- | --- | --- |
| `ns` | `string` |  |
| `paths` | `string[]` | the schemas to choose between |

Defined at line 180.

### `utils.xml.BuildOpts`

| Field | Type | Description |
| --- | --- | --- |
| `dirs?` | `string[]` | schema folders, default schema_dirs(state) |
| `state?` | `utils.xml.State` | default read_state() |
| `out?` | `string` | default catalog_path() |

Defined at line 269.
