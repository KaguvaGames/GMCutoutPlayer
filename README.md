# GMCutoutPlayer

Plays 2D cut-out animations in GameMaker: the `.spla` packages of [SpriteLoop](https://github.com/Balkan-Ram-Games/spriteloop-app), with their skins, part variants, meshes, masks, sprite states and events.
Written in GML: nothing to install, the same on every platform.

GMCutoutPlayer is compatible with SpriteLoop. It is not made or endorsed by SpriteLoop's author.

![The demo character](docs/images/stage.png)

```gml
// Create
pack = cutout_load("hero.spla");          // an included file
hero = cutout_create(pack, x, y, "walk");

// Step
cutout_update(hero);

// Draw
cutout_draw(hero);
```

## When to use it

**A good choice for:**

- Cut-out characters made in SpriteLoop, played with their skins, part variants, masks and events.
- Groups of characters that play the file's own frames: 200 took 3.3 ms a frame on our Windows PC.
- Characters whose arm or item points at the mouse, or that swap single parts during play.

**Better with something else:**

- Short animations without skins or swapped parts: export the frames as pictures and use a normal sprite, which is lighter.
- Many characters with smooth or changing animations: 50 took about 40 ms a frame on our Windows PC, so use sprites for crowds.
- Hair, scarves and clothes that swing with physics: GMSkelPlayer has that, with characters made in Rigby2D.

## Quick start

1. Copy the scripts `CutoutPlayer`, `CutoutPlayer_zip`, `CutoutPlayer_load`, `CutoutPlayer_pose` and `CutoutPlayer_draw`, and the shaders `shd_cutoutplayer`, `shd_cutoutplayer_mask`, `shd_cutoutplayer_page` and
   `shd_cutoutplayer_inset`, from `source/GMCutoutPlayer_gml` into your project.
2. Export a `.spla` package from the editor and add it as an Included File, with a lower-case name.
3. Use the code above.

[docs/GUIDE.md](docs/GUIDE.md) goes through everything with examples. [docs/API.md](docs/API.md) has every function, [docs/FORMAT.md](docs/FORMAT.md) the file.

## What it plays

| In the file | Supported | Notes |
|---|---|---|
| Parts: place, turn, scale, skew, opacity, tint, order | yes | frame by frame, or smooth between frames |
| Skins and part variants | yes | also chosen by the game, part by part |
| Meshes and their moving corners, order of triangles | yes | |
| Sprite states and going over between them | yes | |
| Masks with padding | yes | cut on the CPU, no surfaces. Checked against the editor with padding 0 only |
| Events | yes | none is lost when the game stutters |
| Empty parts, as places to attach things | yes | |
| Smart limbs (IK) | as drawn | the file holds only their finished poses. Aim limbs in the game with `cutout_part_move` |
| Packages zipped again by another program | yes | |
| Other format versions than 1 | **no** | refused with a clear message |

The points of the format we could not check are listed at the end of [docs/FORMAT.md](docs/FORMAT.md).

## Tested on

20 December 2026, GameMaker runtime 2024.14.4.268, VM builds, all with the same code of the player.

| Platform | Self-test | Where |
|---|---|---|
| Windows | 742 passed, 0 failed | a real PC |
| macOS | 742 passed, 0 failed | a real Mac (Apple silicon) |
| Linux | 742 passed, 0 failed | Ubuntu in a virtual machine |
| iOS | 742 passed, 0 failed | simulator only, iOS 27 |
| Android | 742 passed, 0 failed | emulator only, Android 15 |
| iPhone 13 | 742 passed, 0 failed | a real phone, 22 December 2026 |
| Pixel 9 | 742 passed, 0 failed | a real phone, Android 17, 22 December 2026 |
| HTML5 | 552 passed, 0 failed | Edge, without a window. It tries 60 damaged files instead of 250 |

The self-test loads, plays, mixes and draws our two packages and 16 packages by others, refuses damaged files, and checks that all memory is given back. The packages by others are not in this repository, so your own run makes fewer checks.

How right the drawing is:

- **Against the editor itself** (SpriteLoop 0.15.0 on Windows, 20 December 2026). The editor exported a `.spla` package and its own PNG frames of the same animations, and a Windows build of GMCutoutPlayer drew that package. The project was an example character by other people (42 parts, 7 animations, 18 skins), so neither the package nor the pictures are in this repository. Our own `ticko.spla` and `tricky.spla` couldn't be used: the editor opens only its projects, not packages.

  | What | Frames | Average difference | Pixels more than 16 of 255 apart |
  |---|---|---|---|
  | One animation in a skin of 13 variants, package and pictures at 100 % | 3 | 0.02 to 0.06 of 255 | 0.05 to 0.06 % |
  | The same with a moving mesh and two masked parts added | 3 | 0.02 to 0.06 of 255 | 0.06 to 0.09 % |
  | All 7 animations, package and pictures shrunk to 50 % | 21 | 0.14 to 0.20 of 255 | 0.3 to 0.5 % |

  Every difference is on the edges of parts; the shapes, places, order, colours, tints, skins, mesh and masks are the same. At 50 % the editor draws its frames from the full-size artwork, while the package holds artwork already shrunk, so edges come out up to one pixel apart. That is in the package, not in the player: our own reader below gives the same result.
- **Corners:** every corner of the frames we compared is within 0.001 pixels of `tools/reference/reference.py`.
- **Pictures:** 16 pictures drawn by GameMaker differ from that program's by at most 0.1 of 255 on average, and 12 of 255 at the worst point. On the editor's package above the two agree to 0.001 of 255.
- `reference.py` shares no code with the player, but the same people wrote both from the same notes.

Never tried: a tablet, the speed test on a real phone, YYC builds, Opera GX, consoles, other browsers than Edge, GameMaker LTS 2026.

## How many characters

Time for one frame in milliseconds, updating and drawing together, the best of 60 frames. The character is Ticko: 21 parts, two of them masked, one a mesh.

| Characters | Windows PC | Edge on that PC | Edge on a laptop, slowed 4 times: best (average) |
|---|---|---|---|
| 50, normal | 0.9 | 0.2 | 0.6 (2.7) |
| 200, normal | 3.3 | 0.9 | 2.3 (9.2) |
| 1000, normal | 17.7 | 4.8 | 8.5 (28.8) |
| 1, smooth | 0.8 (average) | 0.6 (average) | 2.8 (average) |
| 50, smooth | 39.0 | 16.0 | 54.6 (112) |
| 50, changing animation | 41.2 | 17.5 | 72.6 (140) |

- **Normal** characters show the frames of the file and share their triangles. A few hundred are practical on a PC.
- **Smooth** characters, ones that are **changing** animation and ones with **moved parts** (`cutout_part_move`) each need triangles of their own in every frame. Keep them to about 10 at a time.
- Parts without masks, and fewer parts, make these faster: the two masked parts are about a third of the work.
- **Slow phones:** the browser slowed 4 times stands in for one; no real phone was measured. At 60 frames a second, count on about 200 normal characters there, and only 2 or 3 with triangles of their own, which leaves time for the rest of the game.
- The first time a frame is shown it has to be made. `cutout_prepare` does that while loading: all 168 frames of Ticko take 0.12 s on the PC and 1 MB of memory.

## Demo

`source/GMCutoutPlayer_gml/GMCutoutPlayer.yyp`, for GameMaker LTS 2026 / 2024.14. Its character Ticko was drawn for this project, by code.

![Aiming the arm](docs/images/aim.png)

- **Stage**: every animation, three skins, a variant, smooth or frame by frame, the shapes, the part under the mouse. Events show as words.
- **Aim**: the arm and the item in the hand point at the mouse.
- **Crowd**: 300 characters with the time they take.

## Support

GMSpriteLoop is free, also in games that you sell (see the licence). If it helps your game, you can support Kaguva Games
on Ko-fi: https://ko-fi.com/kaguva. Tips pay for new extensions and test devices. They are never required.

## Licence

Free, also in games you sell, with one line in the credits: *Uses GMCutoutPlayer by Kaguva Games*. See [LICENSE](LICENSE). [LICENSE-THIRD-PARTY.txt](LICENSE-THIRD-PARTY.txt) goes with your game too.
