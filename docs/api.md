# Code reference

One page per module in `lua/utils/`, generated from the code's comments: what each function does, and, for the internal ones especially, why it is done that way. In Neovim, `:help config-api-<module>` opens a module's page.

| Module | What it is |
| --- | --- |
| [`utils.blink`](api/blink.md) | blink.cmp's options (lua/plugins/coding/blink.lua passes them to setup), and its Rust matcher built in the background so the build never freezes Neovim. |
| [`utils.cheatsheet`](api/cheatsheet.md) | The keymap cheat sheet on \<leader>sk: a float of cards, one per which-key group, read live from the mappings. |
| [`utils.clangd`](api/clangd.md) | Gives clangd the right compile_commands.json and toolchain for a project, with no symlink or manual step. |
| [`utils.cmake`](api/cmake.md) | CMake presets and build folders, read from the files instead of parsing `cmake --list-presets` text. |
| [`utils.dap`](api/dap.md) | Debugger setup: signs, the stopped-line highlight, K as the debugger's hover while it is stopped, the breakpoint margin click, and the adapters and launch configs per language (C, C++ and PHP here). |
| [`utils.dataflow.core`](api/dataflow.core.md) | The parts of pass 1 every language shares: units, variables, occurrences, writes, and the helpers the language rules build on. |
| [`utils.dataflow.cpp`](api/dataflow.cpp.md) | C++ rules for the data flow analysis. |
| [`utils.dataflow.cs`](api/dataflow.cs.md) | C# rules for the data flow analysis. |
| [`utils.dataflow`](api/dataflow.md) | Information flow inside one function: which parts of it feed the value under the cursor, or are fed by it. |
| [`utils.dataflow.js`](api/dataflow.js.md) | JavaScript and TypeScript rules for the data flow analysis (the javascript, typescript and tsx grammars share them). |
| [`utils.dataflow.lua`](api/dataflow.lua.md) | Lua rules for the data flow analysis: what each construct reads and writes. |
| [`utils.dataflow.php`](api/dataflow.php.md) | PHP rules for the data flow analysis. |
| [`utils.dotnet`](api/dotnet.md) | Which MSBuild easy-dotnet's server loads, chosen once at startup from the projects in the folder Neovim opens in. |
| [`utils.exe`](api/exe.md) | Executable lookups remembered across sessions, for checks that run at every start. |
| [`utils.files`](api/files.md) | Line counts and line ranges of files on disk, read in chunks and never whole, for the picker's preview of files too big to load (lua/plugins/ui/snacks.lua). |
| [`utils.focus`](api/focus.md) | Focus mode: fades the parts of a function that neither feed nor are fed by the value under the cursor, so the code that matters stands out. |
| [`utils.format`](api/format.md) | :FormatAs [filetype] and grF: format the selected lines as another filetype, for example XML or JSON inside a log file. |
| [`utils.git`](api/git.md) | Git keys: hunk motions that leave diff mode's ]c and [c alone, and the gitsigns keys set per buffer. |
| [`utils`](api/utils.md) | `Utils.<name>` loads lua/utils/\<name>.lua on first use. |
| [`utils.jira`](api/jira.md) | Turns bare issue keys in Markdown into links. |
| [`utils.lsp`](api/lsp.md) | LSP helpers: what each server was started with, the :LspInfo report built from it, the tools mason installs, and the client capabilities every server gets. |
| [`utils.msvc`](api/msvc.md) | The MSVC toolchain environment from vcvarsall.bat, which Visual Studio and its Developer Command Prompt set up before running compilers. |
| [`utils.notes`](api/notes.md) | The Obsidian vault's side of obsidian.nvim (lua/plugins/notes/obsidian.lua): where the vault is, how a new note is named, and the buffer settings that keep Obsidian and Obsidian Sync from seeing anything Obsidian wouldn't write. |
| [`utils.npp`](api/npp.md) | Notepad++ line numbers for log files. |
| [`utils.overseer`](api/overseer.md) | Overseer templates for what overseer cannot discover itself. |
| [`utils.qml`](api/qml.md) | qmlls for QML: Waku shells (Brent's Waku, a Windows shell with a Quickshell-compatible QML API), later Qt apps. |
| [`utils.solution`](api/solution.md) | Visual Studio solutions as a tree: the solution, its solution folders, its projects and its solution items, read from the .sln or .slnx as text (no MSBuild). |
| [`utils.solution_files`](api/solution_files.md) | \<leader>ff, g/ and \<leader>sw with a solution loaded: every file in the solution, as Visual Studio's Go to File lists them, and grep over those files, instead of only what is under Neovim's current folder. |
| [`utils.solution_view`](api/solution_view.md) | The solution view: Snacks' explorer in a second mode, showing a Visual Studio solution as Solution Explorer does. |
| [`utils.statuscolumn`](api/statuscolumn.md) | The status column, in place of Snacks': [debugger][sign][number][fold or git], each slot 2 cells. |
| [`utils.statusline-icons`](api/statusline-icons.md) | Icons for the statusline, each with its own highlight group coloured from the theme. |
| [`utils.statusline`](api/statusline.md) | The statusline (terminal only: VSNeo would draw it inside Visual Studio). |
| [`utils.svn`](api/svn.md) | SVN signs for working copies at work: a mini.diff source (lua/plugins/git/svn.lua) whose reference text is the file's BASE copy, the pristine text svn keeps under .svn. |
| [`utils.treesitter`](api/treesitter.md) | Treesitter helpers: whether a parser or query exists, an indentexpr that falls back when one doesn't, XML's own indent, and grammar sources fetched with git so parsers compile without curl. |
| [`utils.ui`](api/ui.md) | Icons shared by the UI plugins (signs, diagnostics, completion kinds, mason), so every place shows the same ones, and the window bufferline switches buffers in. |
| [`utils.vcxproj`](api/vcxproj.md) | compile_commands.json for Visual Studio C++ projects (.vcxproj), so clangd works on them. |
| [`utils.wezterm`](api/wezterm.md) | Talks to WezTerm, the terminal Neovim runs in, with escape sequences. |
| [`utils.xml`](api/xml.md) | XML schemas for lemminx, found the way Visual Studio finds them: by matching a document's namespace (xmlns) against the targetNamespace of every schema it knows. |
