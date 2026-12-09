# `utils.git`

Git keys: hunk motions that leave diff mode's ]c and [c alone, and the gitsigns keys set per buffer.

Source: `lua/utils/git.lua`. Generated from its comments by `scripts/docs/api.lua`.

## Public functions

### `hunk_motion`

`git.hunk_motion(direction, nav)`

A hunk motion: the next or previous hunk, except in diff mode, where Vim's own ]c / [c move between changes. main had these reversed (`]c` went to the previous hunk) and on ]c/[c, which step 3 gave to Treesitter class moves. SVN buffers pass mini.diff's motion as `nav` (lua/utils/svn.lua).

| Parameter | Type | Description |
| --- | --- | --- |
| `direction` | `"next"\|"prev"` |  |
| `nav?` | `fun(direction: "next"\|"prev")` | moves to the hunk; gitsigns' nav_hunk when nil |

- Returns `fun()`

Defined at line 12.

### `gitsigns_on_attach`

`git.gitsigns_on_attach(buffer)`

Gitsigns keys for one buffer, set when gitsigns attaches.

| Parameter | Type | Description |
| --- | --- | --- |
| `buffer` | `integer` |  |

Defined at line 24.

## Types

### `utils.git`

Defined at line 4.
