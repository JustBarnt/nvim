# `utils.blink`

blink.cmp's options (lua/plugins/coding/blink.lua passes them to setup), and its Rust matcher built in the background so the build never freezes Neovim.

Source: `lua/utils/blink.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `use_rust`

`blink.use_rust()`

Switches the running blink to the Rust matcher, once the library for blink's current commit is built. Uses blink.cmp.fuzzy, internal to blink, so a failure (say a blink update renames it) becomes a notification rather than an error: blink's own setup picks the Rust matcher on the next start anyway.

- Returns `boolean`: switched

Defined at line 149.

### `build`

`blink.build()`

blink.cmp's build hook. cargo takes 3-5 minutes, and waiting for it (the build's :pwait()) froze Neovim that long, so the build runs in the background: blink keeps the Lua matcher meanwhile and switches when the build is done. A session already on the Rust matcher (an update) can't load a second library for the same module, so it is told a restart is needed instead. blink reports the build's own progress and errors.

Defined at line 180.

## Settings and values

### `appearance`

Defined at line 10.

### `keymap`

Default: `{ preset = "default" }`

Defined at line 15.

### `cmdline`

Defined at line 18.

### `completion`

Defined at line 41.

### `signature`

Defined at line 82.

### `sources`

Defined at line 91.

## Types

### `utils.blink`

Defined at line 7.
