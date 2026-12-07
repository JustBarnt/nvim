# QML

qmlls, Qt's QML language server, completes and checks QML, including Waku's shells (Waku is a Windows shell with a
Quickshell-compatible QML API). Use it in a folder with QML files; there is nothing to start.

The terminal only: VSNeo runs no language servers.

Code: [`utils.qml`](../api/qml.md) (`lua/utils/qml.lua`) and the server's start in `after/lsp/qmlls.lua`.

## Which qmlls

The one from a Qt installation, not Mason's: that one is a standalone build with no Qt modules behind it, and QtQuick
types were missing from it. The Qt kit is, in this order:

1. The folder `QTDIR` names, the variable Qt's tools and Qt VS Tools use.
2. The newest version's MSVC 64-bit kit under `C:\Qt`, such as `C:\Qt\6.12.0\msvc2022_64`. Versions compare as numbers,
   so 6.12 is newer than 6.9.

With no kit, `qmlls` from `PATH` starts, with a warning that it may not know Qt's types; with none on `PATH` either,
the warning says to set `QTDIR`.

qmlls starts with `--no-cmake-calls`, since otherwise it starts CMake builds of the project in the background while you
edit, and with Qt's documentation (`C:\Qt\Docs\Qt-<version>`) for hover when that folder exists.

## Import paths

Each is passed with `-I` when its folder exists, once even when two are the same:

1. `WAKU_QML_MODULES`: Waku's `build\<preset>\qml_modules`, which holds `waku`, `waku.widgets` and `Quickshell.*`.
   Set it per machine.
2. `<root>\modules`: the project is a Waku config home, where Waku imports the modules folder (`qs.Commons`,
   `qs.Widgets`, ...).
3. `modules` in the default config home: `WAKU_CONFIG_HOME`, else `~\.config\waku`, for a QML file outside any config
   home.

```pwsh
[Environment]::SetEnvironmentVariable("WAKU_QML_MODULES", "D:\waku\build\msvc-debug\qml_modules", "User")
```

## The project root

The root is the nearest folder holding `shell.qml` or `.git`. A Waku config home is the folder with `shell.qml`; as the
root, each shell gets its own qmlls with its own modules folder on the import path.

## Warnings

Each comes once per session, not on every qmlls start.

| Warning | Cause | Fix |
| --- | --- | --- |
| No Qt found | Neither `QTDIR` nor a kit under `C:\Qt` | Set `QTDIR` to a kit |
| `WAKU_QML_MODULES` doesn't exist | The variable names a missing folder | Point it at the build's `qml_modules` |
| No waku module | The folder has no `waku\qmldir` | Point it at `build\<preset>\qml_modules` |
| No type files yet | Waku is configured but not built: `qmldir` lists a `typeinfo` file that doesn't exist, and qmlls then knows none of Waku's C++ types (`ShellRoot`, `PanelWindow`, ...) | Build once: `cmake --build --preset <preset> --target all_qmltyperegistrations` |
| Modules variable unset | A file in its first 200 lines imports `waku` or `Quickshell`, and `WAKU_QML_MODULES` isn't set | Set it |

## Settings

Values on the module, set from Lua before qmlls starts, or with `:lua` for one session.

| Setting | Default | What it does |
| --- | --- | --- |
| `utils.qml.qt_root` | `C:/Qt` | Where Qt's installer put Qt, for the search of a kit when `QTDIR` isn't set |

```lua
require("utils.qml").qt_root = "D:/Qt"
```
