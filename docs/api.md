# Code reference

One page per module in `lua/utils/`, generated from the code's comments: what each function does, and, for the internal ones especially, why it is done that way. In Neovim, `:help config-api-<module>` opens a module's page.

| Module | What it is |
| --- | --- |
| [`utils.blink`](api/blink.md) |  |
| [`utils.clangd`](api/clangd.md) | Gives clangd the right compile_commands.json and toolchain for a project, with no symlink or manual step. |
| [`utils.cmake`](api/cmake.md) | CMake presets and build folders, read from the files instead of parsing `cmake --list-presets` text. |
| [`utils.dap`](api/dap.md) | Debugger setup: signs, the stopped-line highlight, step keys that exist only while a session runs, and the adapters and launch configs per language (C, C++ and PHP here). |
| [`utils.dataflow.core`](api/dataflow.core.md) | The parts of pass 1 every language shares: units, variables, occurrences, writes, and the helpers the language rules build on. |
| [`utils.dataflow.cpp`](api/dataflow.cpp.md) | C++ rules for the data flow analysis. |
| [`utils.dataflow.cs`](api/dataflow.cs.md) | C# rules for the data flow analysis. |
| [`utils.dataflow`](api/dataflow.md) | Information flow inside one function: which parts of it feed the value under the cursor, or are fed by it. |
| [`utils.dataflow.js`](api/dataflow.js.md) | JavaScript and TypeScript rules for the data flow analysis (the javascript, typescript and tsx grammars share them). |
| [`utils.dataflow.lua`](api/dataflow.lua.md) | Lua rules for the data flow analysis: what each construct reads and writes. |
| [`utils.dataflow.php`](api/dataflow.php.md) | PHP rules for the data flow analysis. |
| [`utils.dotnet`](api/dotnet.md) | Which MSBuild easy-dotnet's server loads, chosen once at startup from the projects in the folder Neovim opens in. |
| [`utils.files`](api/files.md) |  |
| [`utils.focus`](api/focus.md) | Focus mode: fades the parts of a function that neither feed nor are fed by the value under the cursor, so the code that matters stands out. |
| [`utils.format`](api/format.md) | :FormatAs [filetype] and grF: format the selected lines as another filetype, for example XML or JSON inside a log file. |
| [`utils.git`](api/git.md) |  |
| [`utils`](api/utils.md) | `Utils.<name>` loads lua/utils/\<name>.lua on first use. |
| [`utils.lsp`](api/lsp.md) |  |
| [`utils.msvc`](api/msvc.md) | The MSVC toolchain environment from vcvarsall.bat, which Visual Studio and its Developer Command Prompt set up before running compilers. |
| [`utils.npp`](api/npp.md) | Notepad++ line numbers for log files. |
| [`utils.overseer`](api/overseer.md) | Overseer templates for what overseer cannot discover itself. |
| [`utils.qml`](api/qml.md) | qmlls for QML: Waku shells (Brent's Waku, a Windows shell with a Quickshell-compatible QML API), later Qt apps. |
| [`utils.solution`](api/solution.md) | Visual Studio solutions as a tree: the solution, its solution folders, its projects and its solution items, read from the .sln or .slnx as text (no MSBuild). |
| [`utils.solution_view`](api/solution_view.md) | The solution view: Snacks' explorer in a second mode, showing a Visual Studio solution as Solution Explorer does. |
| [`utils.statusline-icons`](api/statusline-icons.md) |  |
| [`utils.statusline`](api/statusline.md) | The statusline (terminal only: VSNeo would draw it inside Visual Studio). |
| [`utils.treesitter`](api/treesitter.md) |  |
| [`utils.ui`](api/ui.md) |  |
| [`utils.vcxproj`](api/vcxproj.md) | compile_commands.json for Visual Studio C++ projects (.vcxproj), so clangd works on them. |
| [`utils.wezterm`](api/wezterm.md) |  |
| [`utils.xml`](api/xml.md) | XML schemas for lemminx, found the way Visual Studio finds them: by matching a document's namespace (xmlns) against the targetNamespace of every schema it knows. |
