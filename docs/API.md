# Every function

Written from the comments in the source by `tools/gen_api.py`. `name = value` is what you get when you leave that argument out.
The [guide](GUIDE.md) shows how they work together.

Functions that can fail return `false` or `undefined` and never stop the game; `cutout_get_error()` then gives the reason as a sentence.

## Loading

### `cutout_load(file)`

Loads a .spla package from a file. Returns the package, or `undefined` (see `cutout_get_error`).
In a browser its pictures arrive a moment later: see `cutout_is_ready`.

### `cutout_load_buffer(buffer, offset = 0, size = -1)`

Loads a .spla package that is already in a buffer, for example after a download. The buffer stays yours and can be deleted at once.
`size` -1 means up to the end of the buffer.

### `cutout_is_ready(pack)`

Whether the pictures of a package have arrived. Outside browsers that is so as soon as `cutout_load` returns.
Drawing a package that is not ready draws nothing.

### `cutout_free(pack)`

Frees a package with its pictures. Characters made from it are not drawn any more.

### `cutout_get_warnings(pack)`

What was damaged or left out of a package, as a list of sentences. Look at it once for each new file.

### `cutout_get_names(pack, what, part = "")`

The names in a package. `what` is "animations", "skins", "parts", "variants" (of one part, or of all), "states" or "events".

### `cutout_set_origin(pack, x, y)`

The point of the canvas, in pixels from its top left corner, that sits at a character's x and y. It starts in the middle.
Set it to the feet to place characters on the floor.

### `cutout_set_filter(pack, smooth)`

Smooth drawing (true, as a package starts) or hard pixels (false), for pixel art.

## Characters

### `cutout_create(pack, x, y, animation = "", skin = "")`

Makes a character from a package. With an animation's name it plays at once; with a skin's name it wears that skin.
Call `cutout_update` in Step and `cutout_draw` in Draw, and `cutout_destroy` when it is not needed any more.

### `cutout_destroy(ch)`

Frees what a character holds. The package stays.

## Playing

### `cutout_play(ch, animation, loop = undefined, mix = 0, from = undefined)`

Plays an animation from its start. Returns false when there is none with that name.
`loop`: true, false, or leave it out for what the file says. `mix`: seconds to go over from the pose of now. The last argument starts at that time.

### `cutout_queue(ch, animation, loop = undefined, mix = 0)`

Plays an animation after the one of now: when it ends, or at the end of its round when it loops. Several wait in a row.

### `cutout_stop(ch)`

Stops and shows nothing until the next `cutout_play`.

### `cutout_pause(ch, hold = true)`

Holds the animation, or goes on with it (false).

### `cutout_set_speed(ch, factor)`

How fast a character plays: 1 is normal, 2 twice as fast, 0 stands still, -1 backwards.

### `cutout_set_smooth(ch, smooth)`

Draws poses between the frames too (true). It starts off, as in the editor: frame by frame. Smooth characters can't share their triangles and cost more.

### `cutout_set_time(ch, seconds)`

Goes to a time of the animation, in seconds. Only the events of that frame are sent.

### `cutout_set_frame(ch, frame)`

Goes to a frame of the animation; the first one is 0. Only the events of that frame are sent.

### `cutout_update(ch, seconds = undefined)`

Moves a character on by `seconds`; left out, by the time since the last step. Call it once in each step.

### `cutout_on(ch, what, fn)`

Calls a function when something happens; `undefined` stops that. `what`:
"event": function(ch, name, data) for the events placed in the editor; "loop": function(ch, animation) at the end of each round; "end": function(ch, animation) when an animation is over.
The function may play another animation or destroy the character.

### `cutout_get_animation(ch)`

The name of the animation that plays, or "".

### `cutout_get_frame(ch)`

The number of the frame that shows, or -1. The first one is 0.

### `cutout_get_time(ch)`

The place in the animation, in seconds.

### `cutout_is_done(ch)`

Whether an animation that does not loop is over.

### `cutout_get_animation_info(pack, animation)`

Facts about an animation of a package: { frames, rate, seconds, loop }, or undefined.

## Skins, variants, hidden parts

### `cutout_set_skin(ch, skin)`

Puts a skin on. "" takes it off. Returns false when there is none with that name.

### `cutout_set_variant(ch, part, variant)`

Shows one variant of a part, whatever the skin says. "" is the part's own picture.

### `cutout_clear_variant(ch, part = "")`

Goes back to what the skin says, for one part or ("") for all.

### `cutout_part_set_visible(ch, part, show)`

Hides a part, or shows it again as the skin says.

## Parts and places

### `cutout_part_move(ch, parts, dx = 0, dy = 0, turn = 0, grow = 1)`

Moves a part, or a list of parts as one piece, on top of the animation: aim an arm, turn a head. Use it again to change it; without numbers it ends.
The pieces turn and grow around the pivot of the first part. `dx` and `dy` are pixels of the canvas, `turn` degrees (counterclockwise, as image_angle).
The file does not say which part hangs on which, so name every part that has to go along.

### `cutout_part_get(ch, part)`

Where a part is now in the room: { x, y, angle, xscale, yscale, alpha, visible }, or undefined. x and y are its pivot.
The numbers fit `draw_sprite_ext`, to draw something of your own there. Empty parts made in the editor are good for this.

### `cutout_canvas_to_room(ch, x, y)`

A point of the canvas in the room: [x, y].

### `cutout_get_bounds(ch, part = "")`

The box around all that is drawn now: [left, top, right, bottom] in the room, or undefined when nothing shows. With a part's name, only around that part.

### `cutout_part_at(ch, x, y)`

The name of the part in front at a point of the room, or "". It looks at the shape of the pictures and meshes, not at their pixels.

## Drawing

### `cutout_draw(ch)`

Draws a character. Call it in a Draw event.

### `cutout_draw_list(list)`

Draws many characters, in the order of the array. It is faster than drawing them one by one.
A shader that is set stays in use: the pictures have their colours multiplied by alpha, and colour and alpha of the character come in the uniform `u_cutout_tint`.

### `cutout_prepare(pack, animation = "", skin = "")`

Makes the triangles of an animation now instead of when each frame is first drawn, for example while a level loads. Without names: all animations, no skin.

### `cutout_set_cache_limit(bytes)`

How much graphics memory the shared triangles of all packages may take, in bytes. It starts at 64 MB.

### `cutout_get_usage()`

What the library holds now: { packs, frames, bytes }. `bytes` is the memory of the shared triangles.

### `cutout_draw_debug(ch)`

Draws the edges of every shape and the pivots of all parts, to look for mistakes.
