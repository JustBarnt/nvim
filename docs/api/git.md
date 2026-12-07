# `utils.git`

Git keys: hunk motions that leave diff mode's ]c and [c alone, and the gitsigns keys set per buffer.

Source: `lua/utils/git.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `hunk_motion`

`git.hunk_motion(direction)`

A hunk motion: gitsigns' next or previous hunk, except in diff mode, where Vim's own ]c / [c move between changes. main had these reversed (`]c` went to the previous hunk) and on ]c/[c, which step 3 gave to Treesitter class moves.

| Parameter | Type | Description |
| --- | --- | --- |
| `direction` | `"next"\|"prev"` |  |

- Returns `fun()`

Defined at line 11.

### `gitsigns_on_attach`

`git.gitsigns_on_attach(buffer)`

Gitsigns keys for one buffer, set when gitsigns attaches.

| Parameter | Type | Description |
| --- | --- | --- |
| `buffer` | `integer` |  |

Defined at line 23.

## Types

### `utils.git`

Defined at line 4.
