# `utils.ui`

Icons shared by the UI plugins (signs, diagnostics, completion kinds, mason), so every place shows the same ones, and the window bufferline switches buffers in.

Source: `lua/utils/ui.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `in_main_window`

`ui.in_main_window(fn)`

Runs `fn` in a window that can switch buffers: the current one when it can, else the previous window, else the first window of the tab showing a file. Clicking a bufferline tab or \<S-h>/\<S-l> in a nvim-dap-view window failed with E1513 ('winfixbuf' is enabled); the buffer now opens in the code window instead.

| Parameter | Type | Description |
| --- | --- | --- |
| `fn` | `fun()` |  |

Defined at line 176.

## Internal functions

### `can_switch`

`can_switch(win, file_only)`

Whether a buffer switch can happen in the window: a normal window (not floating) without 'winfixbuf'. nvim-dap-view, Snacks' explorer and other panels set 'winfixbuf' so their windows keep their buffer.

| Parameter | Type | Description |
| --- | --- | --- |
| `win` | `integer` |  |
| `file_only` | `boolean` | also require a file buffer (buftype "") |

- Returns `boolean`

Defined at line 162.

## Settings and values

### `icons`

Defined at line 7.

### `key_groups`

The key groups, in which-key's spec form: the prefix and its name. which-key's spec names its groups from this list and the cheat sheet (utils/cheatsheet.lua) makes a card of each, so the two never drift apart.

Defined at line 100.

### `kind_filter`

Defined at line 122.

## Types

### `utils.ui`

Defined at line 5.
