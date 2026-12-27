# Documentation

This is the documentation of a Neovim config for Windows that serves two hosts from one `init.lua`: terminal Neovim
and VSNeo. Start with [the configuration](layout.md) for the layout, or open a feature's page for what you can do with
it.

The pages are Markdown on GitHub and `:help` in Neovim: `:help config-index` opens this page, and every page below
has the tag shown beside it. A heading's tag is its page's tag, a `-` and the heading's GitHub anchor: lower case,
spaces as `-`, punctuation dropped, as in `config-solution-view-opening` or `config-vcxproj-stale-databases`.

## The two hosts

| Host | What it is |
| --- | --- |
| Terminal | Neovim nightly (0.13 or newer), with everything: LSP, completion, debugging, git, tasks and the UI plugins |
| [VSNeo](https://github.com/knilecrack/VSNeo) | A Visual Studio extension that runs Neovim headless. Neovim handles modes, motions and text editing; Visual Studio keeps files, IntelliSense, the debugger and its own UI |

A plugin loads in VSNeo only when its spec says `vsneo = true`; [Plugins in VSNeo](layout.md#plugins-in-vsneo) has the
rule. Each feature's page says where it works: the solution view, for instance, is in the terminal only, because
Visual Studio has its own Solution Explorer.

## Pages

| Page | `:help` tag | Covers |
| --- | --- | --- |
| [The configuration](layout.md) | `config-layout` | `init.lua`'s order, the folders, plugins and which load in VSNeo, language servers, options, the checks |
| [Architecture](architecture.md) | `config-architecture` | How the parts work inside and why they were built that way: the decisions, the measurements, what was tried first |
| [Keymaps](keymaps.md) | `config-keymaps` | Every mapping the config sets, for the terminal and for VSNeo (generated) |
| [Code reference](api.md) | `config-api` | Every function in `lua/utils/`, public and internal, with its comment (generated) |
| [Solution view](solution-view.md) | `config-solution-view` | The explorer shows a Visual Studio solution as Solution Explorer does |
| [vcxproj](features/vcxproj.md) | `config-vcxproj` | `:VcxprojDatabase`: a compilation database from a `.vcxproj`'s configuration |
| [clangd](features/clangd.md) | `config-clangd` | How clangd finds its database and toolchain, and `:ClangdDatabase` |
| [C#](features/csharp.md) | `config-csharp` | Roslyn through easy-dotnet: the MSBuild it builds with, `SolutionDir` and C++/CLI references |
| [Tasks](features/tasks.md) | `config-tasks` | Overseer templates: CMake presets, MSBuild build, rebuild and clean, git checkout |
| [XML](features/xml.md) | `config-xml` | lemminx's schema catalog, `:XmlSchemaAdd`, MSBuild files' validation, large files |
| [QML](features/qml.md) | `config-qml` | qmlls from the Qt installation, its modules and warnings |
| [Notepad++ lines](features/npp.md) | `config-npp` | Line numbers in logs: `:NppLine`, `gL` and the statusline item |
| [JSON](features/json.md) | `config-json` | jsonls with SchemaStore and the extra schemas |
| [Focus mode](features/focus.md) | `config-focus` | Fading the code outside the data flow of the value under the cursor, `<leader>uf` |
| [Cheat sheet](features/cheatsheet.md) | `config-cheatsheet` | `<leader>sk`: a float of keymap cards, one per which-key group |
| [Git](features/git.md) | `config-git` | diffview-plus: diffs, file history, branch comparison and merge conflicts |
| [SVN](features/svn.md) | `config-svn` | gitsigns-like signs, hunk keys, statusline counts and blame for SVN working copies |
| [Jira links](features/jira.md) | `config-jira` | Bare issue keys in Markdown become links as you leave insert mode |
| [Obsidian](features/obsidian.md) | `config-obsidian` | obsidian.nvim for the SecondBrain vault: daily notes, links, renames, and what keeps the vault as Obsidian writes it |

Installing the config, and the programs it needs, is in the repository's `README.md`.
