# Focus mode

Focus mode fades the parts of a function that neither feed the value under the cursor nor are fed by it, so the code
that matters to that value stands out. It is on by default: rest the cursor on a variable to read its flow, and use
`<leader>uf` to turn it off when you want the whole function plain.

The terminal only: in VSNeo, Visual Studio draws the text.

It is the plugin [throughline.nvim](https://github.com/JustBarnt/throughline.nvim), spec in
`lua/plugins/ui/throughline.lua`, with its checkout in `D:/Personal/Github/throughline.nvim`. `:h throughline` covers
what fades, the languages, the options, the highlights and the Lua API.

## Keys

| Key | What it does |
| --- | --- |
| `<leader>uf` | Turn focus mode off or on, in every buffer. A notification says which |

`:Throughline on`, `off` and `toggle` do the same from the command line.

## In this config

The plugin's defaults are used: `vim.g.throughline` is not set. To change the delay or how far faded text fades, set it
anywhere in the config, for example `vim.g.throughline = { alpha = 0.25 }`.
