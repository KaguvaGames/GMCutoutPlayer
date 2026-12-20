# Guide

How to use GMCutoutPlayer, from the first character to a crowd. [API.md](API.md) has every function.

## 1. Getting a character into the game

In SpriteLoop, export the project as a `.spla` package. Add that one file to your GameMaker project as an *Included File*, with a lower-case name. Pictures, animations and skins are all inside.

```gml
// Create event of a controller: load each package once
global.hero_pack = cutout_load("hero.spla");
if (global.hero_pack == undefined) show_debug_message(cutout_get_error());
else cutout_set_origin(global.hero_pack, 256, 434);   // the point of the canvas between the feet

// Create event of the player
hero = cutout_create(global.hero_pack, x, y, "idle");

// Step
hero.x = x;
hero.y = y;
cutout_update(hero);

// Draw
cutout_draw(hero);

// Clean Up
cutout_destroy(hero);
```

A hundred enemies share one package: load once, create a hundred characters.

- **Downloaded files:** `cutout_load_buffer(buffer)` loads a package that is already in memory.
- **In a browser** the pictures arrive a moment later. Drawing before that shows nothing. `cutout_is_ready(pack)` says when they are there.
- **What was damaged or left out** of a file is in `cutout_get_warnings(pack)`. Look at it once for each new file.
- **When you don't need it any more:** `cutout_free(pack)`.

## 2. Place, size and colour

Set these fields of a character whenever you like:

```gml
hero.x = 300;        hero.y = 500;      // where the package's origin is in the room
hero.xscale = -1;    hero.yscale = 1;   // -1 looks the other way
hero.angle = 15;                        // degrees, counterclockwise
hero.colour = c_red; hero.alpha = 0.5;
```

The origin starts in the middle of the canvas. `cutout_set_origin(pack, x, y)` moves it, for all characters of the package.

## 3. Animations

```gml
cutout_play(hero, "walk");                 // loops if the file says so
cutout_play(hero, "attack", false);        // once
cutout_play(hero, "run", true, 0.2);       // goes over from the pose of now in 0.2 seconds
cutout_queue(hero, "idle", true, 0.2);     // afterwards
cutout_set_speed(hero, 1.5);               // 0 stands still, -1 goes backwards
cutout_pause(hero);  cutout_pause(hero, false);
```

`cutout_play` starts from the beginning each time. So don't call it in every step:

```gml
var want = moving ? "walk" : "idle";
if (cutout_get_animation(hero) != want) cutout_play(hero, want, true, 0.15);
```

Names are found by id, by key, or by the shown name in capitals or not.

**Frame by frame or smooth.** A package holds finished frames. The player shows them one after the other, as the editor does. `cutout_set_smooth(hero, true)` also draws what lies between two frames: nice for 12 frames a second on a fast
screen, but such a character can't share its triangles and costs more (see the README).

**Going over** from one animation to another mixes place, turn, size, colour and meshes of the same parts. A part that only one of them has fades. Pictures and draw order change at once.

## 4. Events

Events you placed in the editor call a function:

```gml
cutout_on(hero, "event", function(_ch, _name, _data) {
    if (_name == "step") audio_play_sound(snd_step, 1, false);
    if (_name == "hit") with (obj_player) strike(real(_data));
});
cutout_on(hero, "end", function(_ch, _animation) { cutout_play(_ch, "idle", true, 0.2); });
```

Also `"loop"`, at the end of each round. None is left out when the game stutters, and each comes once. The function may play another animation or destroy the character.

## 5. Skins, variants, hidden parts

```gml
cutout_set_skin(hero, "knight");            // "" takes it off
cutout_set_variant(hero, "hat", "crown");   // one part, whatever the skin says; "" is its own picture
cutout_clear_variant(hero, "hat");          // back to what the skin says
cutout_part_set_visible(hero, "sword", false);
```

`cutout_get_names(pack, "skins")` lists them; also `"animations"`, `"parts"`, `"variants"`, `"states"` and `"events"`.

## 6. Where a part is

```gml
var hand = cutout_part_get(hero, "grip");
draw_sprite_ext(spr_torch, 0, hand.x, hand.y, hand.xscale, hand.yscale, hand.angle, c_white, 1);
```

Empty parts made in the editor are good for this: hands, muzzles, places for names.

`cutout_get_bounds(hero)` is the box around everything that shows, and `cutout_part_at(hero, mouse_x, mouse_y)` the part under a point.

## 7. Moving parts yourself

```gml
// turn a whole arm towards the mouse
var arm = ["upper_arm", "forearm", "sword"];
cutout_part_move(hero, arm);                                         // away with the old move, to measure
var a = cutout_part_get(hero, "upper_arm"), b = cutout_part_get(hero, "sword");
cutout_part_move(hero, arm, 0, 0, angle_difference(point_direction(a.x, a.y, mouse_x, mouse_y), point_direction(a.x, a.y, b.x, b.y)));
```

The move goes on top of the animation until you change it. The first part named is the pivot. **The file does not say which part hangs on which**, so name all that have to go along.

**Smart limbs** made in the editor play as drawn: the file holds their finished poses, not their targets. `cutout_part_move` is the way to aim them in the game.

## 8. Drawing

- `cutout_draw(ch)` draws one character and `cutout_draw_list(array)` many, in the order of the array. The list is faster.
- Blend mode, filter, shader and world matrix are the same afterwards as before.
- Set your own shader first and it is used. The pictures are *premultiplied* (colour already multiplied by alpha), so the shader must give a premultiplied colour too. The colour and alpha of the character arrive in `uniform vec4 u_cutout_tint`.
- `cutout_set_filter(pack, false)` gives hard pixels, for pixel art.
- `cutout_draw_debug(ch)` shows shapes and pivots.

**Crowds.** The first time a frame is drawn its triangles are kept, and all characters with the same skin and variants use them. Each character is then one draw call (two or more when the pictures need several texture pages). This does not work
for a character that is smooth, going over to another animation, or has moved parts; it works again when that ends.

- `cutout_prepare(pack, "walk", "knight")` makes the triangles while a level loads.
- `cutout_set_cache_limit(bytes)` limits the memory they take (64 MB at the start). Those not used for longest go first.

## 9. When something is wrong

| What you see | Why |
|---|---|
| `cutout_load` gives `undefined` | `cutout_get_error()` says it: no file, damaged, a newer format version... |
| Nothing shows | In a browser: `cutout_is_ready` is still false. Elsewhere: no animation plays, or the character is far away because the origin is the middle of the canvas |
| Missing in a build but fine on Windows | The name of the included file has capitals |
| One part is wrong | Look at `cutout_get_warnings(pack)`, then at the doubtful points in [FORMAT.md](FORMAT.md) |
