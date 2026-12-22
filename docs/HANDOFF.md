# Hand-over notes

| Path | What |
|---|---|
| `source/GMCutoutPlayer_gml/scripts/CutoutPlayer_zip` | the zip: its list, checks, unpacking in GML |
| `.../CutoutPlayer_load` | manifest to flat arrays; pictures to texture pages |
| `.../CutoutPlayer_pose` | looks, order, matrices, triangles, masks, mixing |
| `.../CutoutPlayer` | characters: playing, events, skins, parts, boxes |
| `.../CutoutPlayer_draw` | drawing, shared triangles and their memory limit |
| `.../scr_tests`, `scr_tests_player` | the self-test |
| `.../scr_demo` | the demo and the speed test |
| `tools/make_files.sh` | makes Ticko, the test packages and the reference values again |
| `tools/reference/reference.py` | a second way from the file to corners and pictures |
| `tools/gen_project.py`, `gen_api.py` | write the `.yy`/`.yyp` files and `docs/API.md` |
| `tools/windows`, `web`, `linux`, `mac`, `android` | build a copy with Igor and run the test |

Never use `gm-cli resourcetool`. Add a script as a folder with a `.gml`, then run `gen_project.py`.

To test with other people's packages, put `name.spla`, `name.golden.json`, `name.pictures.json` and a `list.json` of names in `datafiles/ref/`, which git ignores.

## How it draws

A frame becomes a vertex buffer in canvas pixels. A world matrix places it, and one uniform holds colour and alpha. Frames of one look (skin, chosen variants, hidden parts) are kept frozen and shared. A character that mixes, is smooth or
has moved parts gets a buffer of its own. Pages are premultiplied, with the edge of each picture drawn once more around it.

A masked part is cut to the shape of its mask (a picture's four corners, or each triangle of a mesh). Each corner also gets its place on the mask's picture, and the shader multiplies by the alpha there. Padding makes a shrunk copy of the mask's
picture on the page while loading.

## Traps

- `all`, `other` and `depth` can't be names of local variables.
- GameMaker takes numbers less than 0.00001 apart for equal. Frame edges are therefore compared as whole numbers.
- `div` cuts to 32 bits in browsers. Use `floor(a / b)` for anything that can pass 2147483647.
- `buffer_decompress` can't open a zip's data: it refuses it on desktop and gives wrong bytes in browsers. Hence our own unpacking.
- An accessor right behind a call, `json_parse(t)[$ k]`, stops the 2024.14 compiler with a NullReferenceException and no line number. Igor carries on and packs a broken game: look for "exited with non-zero status".
- `[$78` is read as the accessor `[$`. Write `[78` or `[ $78`.
- In browsers `json_parse` can hide fields called like built-in variables. `__cutout_repair` stores them again.
- In browsers `sprite_add` gives a sprite without a size until the picture has arrived.

## Speed

`CUTOUTPLAYER_RUN=speed` (or `?speedtest=1`) measures. A character with a pose of its own took about 0.35 ms on a Mac mini: a third for its two masked parts (cutting the triangles), a fifth for `__cutout_between`, the rest spread over the 21 parts.
To go much further, masked parts would have to be cut in the shader, which needs the mask's place on the page in every corner. `plain` rows, `look.show` and `look.deep` are there to skip work that nearly never changes anything.

## Still to do

The speed test on a real phone, YYC, Opera GX, GameMaker LTS 2026. The comparison with the editor (README) used one example project by other people: masks with padding, variants turned and moved at once, and meshFit variants were not in it.

To compare again: the editor opens a `.spriteloop` project from its command line; its window is a WebView2, which `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=<n>` (with its own `WEBVIEW2_USER_DATA_FOLDER`) lets a script drive. Export a `.spla` and an image sequence at 100 % and draw the package with the self-test's picture check.
