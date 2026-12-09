# `utils.ui`

Icons shared by the UI plugins (signs, diagnostics, completion kinds, mason), so every place shows the same ones, and the window bufferline switches buffers in.

Source: `lua/utils/ui.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `in_main_window`

`ui.in_main_window(fn)`

Runs `fn` in a window that shows files: the current one when it does, else the previous window, else the first such window of the tab. A bufferline click or \<S-h>/\<S-l> from a debugger panel opens the buffer in the code window instead of failing (E1513) or replacing the panel.

| Parameter | Type | Description |
| --- | --- | --- |
| `fn` | `fun()` |  |

Defined at line 173.

## Internal functions

### `can_switch`

`can_switch(win)`

Whether a file buffer should open in the window: a normal window (not floating), without 'winfixbuf', showing a file (buftype ""). Panels fail one of these: nvim-dap-view and Snacks' explorer set 'winfixbuf' (a switch fails with E1513); nvim-dap-ui's elements, the REPL and help are nofile or help buffers, which a switch would replace.

| Parameter | Type | Description |
| --- | --- | --- |
| `win` | `integer` |  |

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
