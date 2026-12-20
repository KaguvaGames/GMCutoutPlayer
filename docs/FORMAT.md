# The .spla file, as GMCutoutPlayer reads it

Notes about format version 1. They were put together from what SpriteLoop's author says in public, from looking at example files, and from reading two open-source readers (see
[LICENSE-THIRD-PARTY.txt](../LICENSE-THIRD-PARTY.txt)). This is not an official description: the editor's author may know better.

A `.spla` file is a zip with `manifest.json` (UTF-8) and the pictures (`assets/*.png`). The editor stores them without packing. GMCutoutPlayer also opens packages that were packed again with "deflate".

Every frame is stored finished: the editor has already worked out parents, easing, smart limbs and warps. So a player needs no bones, and the file can't say which part hangs on which.

## manifest.json

| Field | Meaning |
|---|---|
| `format`, `version` | `"spla"`, `1`. Another version is refused |
| `name` | name of the project |
| `canvas` | `width`, `height` in pixels. X goes right, Y goes down, 0,0 is the top left corner |
| `parts` | list of parts |
| `variants` | other pictures for parts |
| `states` | sprite states: `id`, `part`, `key`, `name` |
| `skins` | `id`, `name`, `parts` |
| `animations` | list of animations |

**A part:** `id`, `key`, `name`, `kind` (`"image"` or `"empty"`; `transformOnly` also means empty), `asset`, `width`, `height`, `pivot` {`x`, `y`} in pixels of the picture (the middle when it is missing), `drawOrder`, `visible`,
`mesh` {`vertices` [{`x`, `y`, `u`, `v`}], `indices`}, `mask` {`source`: id of a part, `padding`: pixels}.

**A variant:** `id`, `part`, `key`, `name`, `asset`, `width`, `height`, `offsetX`, `offsetY`, `rotation`, `zOffset`. Its picture is centred on the part's picture, then moved by the offset; it turns around the part's pivot.

**A skin's `parts`:** for each part id {`visible`, `variant`, `states`: {state id: variant id or null}}. What a part shows is, in this order: nothing if the skin (or else the part) hides it; the variant the game chose; the variant of its
state; the skin's variant; its own picture.

**An animation:** `id`, `name`, `fps`, `loop`, `frameCount`, `frames` [{`index`, `sourceFrame`, `parts`, `events` [{`name`, `data`}]}].

**A part in a frame:**

| Field | Meaning |
|---|---|
| `part` | id of the part |
| `x`, `y` | where its pivot is on the canvas |
| `rotation` | degrees, clockwise |
| `skewX`, `skewY` | degrees |
| `scaleX`, `scaleY` | 1 is its own size |
| `opacity`, `tint` | 0 to 1; `tint` is [red, green, blue] |
| `zOffset` | added to `drawOrder` in this frame |
| `state`, `nextState`, `stateMix` | the sprite state, and how far it has gone over to the next one |
| `vertices` | where the corners of the mesh are now, in pixels of the picture |
| `triangleOrder` | the order in which the triangles are drawn |

## From a picture to the canvas

A point of the picture, measured from the pivot, is first scaled, then skewed (`x + y tan(skewX)`, `y + x tan(skewY)`), then turned, then moved to `x`, `y`.

Parts are drawn from the lowest `drawOrder + zOffset` to the highest. Equal ones: lower `drawOrder` first, then the order in the file.

## Not certain

Checked against SpriteLoop 0.15.0's own pictures (see the README): skew and rotation on one part (the order above is right), tints, moved variants, a moving mesh, and masks with `padding` 0.

The example files we had don't show these, so we could not check them against the editor:

- **Variants that are turned and moved at the same time.** We turn the moved picture around the part's pivot.
- **A variant on a part with a mesh** (`meshFit`). We stretch it over the mesh.
- **Masks with padding.** A part with a mask shows where its source part is drawn; `padding` takes that many pixels off the source's edge.
