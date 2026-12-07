# `utils.qml`

qmlls for QML: Waku shells (Brent's Waku, a Windows shell with a Quickshell-compatible QML API), later Qt apps. Qt's types complete only with the qmlls of a Qt installation, which finds that Qt's QML modules by itself; Mason's qmlls is a standalone build with none behind it (tested: QtQuick types missing, as with `--bare`). Waku's types need Waku's build folder of modules as an import path (its docs/building.md: "for an editor, pass it to qmlls").

Source: `lua/utils/qml.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `qt_dir`

`qml.qt_dir()`

The Qt kit folder (C:\Qt\6.12.0\msvc2022_64): QTDIR when set (the variable Qt's tools and Qt VS Tools use), else the newest version's MSVC 64-bit kit under qt_root.

- Returns `string?`

Defined at line 46.

### `reset_warnings`

`qml.reset_warnings()`

Forgets the messages shown, so they can come again (tests).

Defined at line 91.

### `check_buffer`

`qml.check_buffer(buf)`

on_attach for qmlls: a file that imports Waku's modules while WAKU_QML_MODULES isn't set.

| Parameter | Type | Description |
| --- | --- | --- |
| `buf` | `integer` |  |

Defined at line 126.

### `cmd`

`qml.cmd(root)`

The qmlls command for a project. Each import path only when its folder exists: - WAKU_QML_MODULES, set per machine to Waku's build\\<preset>\qml_modules (waku, waku.widgets, Quickshell.\*); - \<root>\modules: the project is a Waku config home (the folder with shell.qml, see after/lsp/qmlls.lua), and Waku

```text
  imports its modules folder (D:\waku-octalia\modules holds qs.Commons, qs.Widgets...);
```

- the default config home's modules, for a QML file outside any config home. --no-cmake-calls: qmlls otherwise starts CMake builds of a project in the background while you edit.

| Parameter | Type | Description |
| --- | --- | --- |
| `root?` | `string` |  |

- Returns `string[]`

Defined at line 149.

## Internal functions

### `is_dir`

`is_dir(path)`

| Parameter | Type | Description |
| --- | --- | --- |
| `path` | `string?` |  |

- Returns `boolean`

Defined at line 14.

### `parts`

`parts(version)`

"6.12.0" -> { 6, 12, 0 }: compared numerically, so 6.12 is newer than 6.9.

| Parameter | Type | Description |
| --- | --- | --- |
| `version` | `string` |  |

- Returns `integer[]`

Defined at line 22.

### `newer`

`newer(a, b)`

| Parameter | Type | Description |
| --- | --- | --- |
| `a` | `string` |  |
| `b` | `string` |  |

- Returns `boolean`: a is newer than b

Defined at line 33.

### `docs_dir`

`docs_dir(qt_dir)`

Qt's documentation for the kit, for hover: the installer puts it in \<root>\Docs\Qt-\<version>.

| Parameter | Type | Description |
| --- | --- | --- |
| `qt_dir` | `string` |  |

- Returns `string?`

Defined at line 66.

### `waku_config_home`

`waku_config_home()`

Waku's config home, as Waku finds it: WAKU_CONFIG_HOME, else %USERPROFILE%\.config\waku.

- Returns `string`

Defined at line 74.

### `warn`

`warn(key, msg)`

| Parameter | Type | Description |
| --- | --- | --- |
| `key` | `string` |  |
| `msg` | `string` |  |

Defined at line 83.

### `check_waku_modules`

`check_waku_modules(dir)`

Checks WAKU_QML_MODULES when it is set: the folder exists, and its waku module has the .qmltypes that a Waku build writes. A configured but unbuilt build folder has the qmldir files without them, and qmlls then knows none of Waku's C++ types (ShellRoot, PanelWindow...).

| Parameter | Type | Description |
| --- | --- | --- |
| `dir` | `string` |  |

Defined at line 99.

## Settings and values

### `qt_root`

Where the Qt installer puts Qt when QTDIR isn't set: \<root>\\<version>\\<kit>, e.g. C:\Qt\6.12.0\msvc2022_64.

Default: `"C:/Qt"`

Defined at line 10.

## Types

### `utils.qml`

Defined at line 7.
