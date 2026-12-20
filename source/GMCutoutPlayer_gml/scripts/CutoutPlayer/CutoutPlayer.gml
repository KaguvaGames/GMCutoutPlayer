// GMCutoutPlayer: characters that play the animations of a .spla package. docs/GUIDE.md explains it with examples.
// Names that start with __cutout are private.
//
// A character is a struct. Its fields x, y, xscale, yscale, angle, colour and alpha are yours to change at any time; they work like those of an instance.

/// Makes a character from a package. With an animation's name it plays at once; with a skin's name it wears that skin.
/// Call `cutout_update` in Step and `cutout_draw` in Draw, and `cutout_destroy` when it is not needed any more.
function cutout_create(pack, xx, yy, animation = "", skin = "") {
    var ch = {
        x: xx, y: yy, xscale: 1, yscale: 1, angle: 0, colour: c_white, alpha: 1,
        pack: pack, freed: false, serial: 0,
        anim: -1, at: 0, rate: 1, smooth: false, looping: true, paused: false, done: false, queue: [],
        old: undefined, mix_at: 0, mix_long: 0, mix_events: false,
        skin: -1, over: array_create(pack.part_count, -2), hide: array_create(pack.part_count, false), look: undefined, moved: [],
        on_event: undefined, on_loop: undefined, on_end: undefined,
        dirty: true, pose: undefined, live: undefined, shared: false, work: undefined, work_old: undefined, work_new: undefined
    };
    if (skin != "") cutout_set_skin(ch, skin);
    if (animation != "") cutout_play(ch, animation);
    return ch;
}

/// Frees what a character holds. The package stays.
function cutout_destroy(ch) {
    if (ch.freed) return;
    ch.freed = true;
    ch.serial++;
    if (ch.live != undefined) for (var i = 0; i < array_length(ch.live.vb); i++) vertex_delete_buffer(ch.live.vb[i]);
    ch.live = undefined;
    ch.pose = undefined;
    ch.queue = [];
}

// ---- playing ------------------------------------------------------------------------------------

/// Plays an animation from its start. Returns false when there is none with that name.
/// `loop`: true, false, or leave it out for what the file says. `mix`: seconds to go over from the pose of now. The last argument starts at that time.
function cutout_play(ch, animation, loop = undefined, mix = 0, from = undefined) {
    var i = __cutout_animation(ch, animation);
    if (i < 0) return false;
    ch.queue = [];
    __cutout_start(ch, i, loop, mix, from);
    return true;
}

/// Plays an animation after the one of now: when it ends, or at the end of its round when it loops. Several wait in a row.
function cutout_queue(ch, animation, loop = undefined, mix = 0) {
    var i = __cutout_animation(ch, animation);
    if (i < 0) return false;
    if (ch.anim < 0 || ch.done) __cutout_start(ch, i, loop, mix);
    else array_push(ch.queue, [i, loop, mix]);
    return true;
}

function __cutout_animation(ch, name) {
    if (ch.freed) return -1;
    var i = __cutout_find(ch.pack.anims, name);
    if (i >= 0) if (ch.pack.anim[i].n == 0) i = -1;
    if (i < 0) __cutout_error("there is no animation '" + string(name) + "' with frames in this package");
    return i;
}

function __cutout_start(ch, index, loop, mix, from = undefined) {
    var a = ch.pack.anim[index], serial;
    ch.serial++;
    serial = ch.serial;
    if (mix > 0 && ch.anim >= 0) {
        // Between two animations already: keep the pose of now as it is. Else the old animation goes on below the new one.
        if (ch.old != undefined) ch.old = { pose: __cutout_pose_copy(__cutout_mixed(ch)), anim: -1, at: 0, looping: false };
        else ch.old = { pose: undefined, anim: ch.anim, at: ch.at, looping: ch.looping };
        ch.mix_at = 0;
        ch.mix_long = mix;
    }
    else ch.old = undefined;
    ch.anim = index;
    ch.looping = loop == undefined ? a.loop : bool(loop);
    ch.done = false;
    ch.dirty = true;
    ch.at = from != undefined ? clamp(from * a.rate, 0, a.n) : (ch.rate < 0 ? a.n : 0);
    if (ch.rate < 0 && ch.at >= a.n) ch.at = a.n - 0.00001;
    __cutout_emit(ch, __cutout_frame(ch.at, a.n), serial);
}

/// Stops and shows nothing until the next `cutout_play`.
function cutout_stop(ch) {
    ch.serial++;
    ch.anim = -1;
    ch.at = 0;
    ch.old = undefined;
    ch.queue = [];
    ch.done = false;
    ch.dirty = true;
}

/// Holds the animation, or goes on with it (false).
function cutout_pause(ch, hold = true) {
    ch.paused = hold;
}

/// How fast a character plays: 1 is normal, 2 twice as fast, 0 stands still, -1 backwards.
function cutout_set_speed(ch, factor) {
    ch.rate = is_numeric(factor) ? clamp(real(factor), -1000, 1000) : 1;
}

/// Draws poses between the frames too (true). It starts off, as in the editor: frame by frame. Smooth characters can't share their triangles and cost more.
function cutout_set_smooth(ch, smooth) {
    ch.smooth = smooth;
    ch.dirty = true;
}

/// Goes to a time of the animation, in seconds. Only the events of that frame are sent.
function cutout_set_time(ch, seconds) {
    if (ch.anim < 0) return;
    var a = ch.pack.anim[ch.anim];
    __cutout_jump(ch, ch.looping ? __cutout_wrap(seconds * a.rate, a.n) : clamp(seconds * a.rate, 0, a.n - 0.00001));
}

/// Goes to a frame of the animation; the first one is 0. Only the events of that frame are sent.
function cutout_set_frame(ch, frame) {
    if (ch.anim < 0) return;
    __cutout_jump(ch, clamp(floor(frame), 0, ch.pack.anim[ch.anim].n - 1));
}

function __cutout_jump(ch, at) {
    ch.serial++;
    ch.at = at;
    ch.old = undefined;
    ch.done = false;
    ch.dirty = true;
    __cutout_emit(ch, __cutout_frame(at, ch.pack.anim[ch.anim].n), ch.serial);
}

function __cutout_wrap(at, n) {
    at -= floor(at / n) * n;
    return at >= n ? 0 : max(0, at);
}

/// The frame shown at a place in an animation.
function __cutout_frame(at, n) {
    return clamp(floor(at + 0.000001), 0, n - 1);
}

/// Moves a character on by `seconds`; left out, by the time since the last step. Call it once in each step.
function cutout_update(ch, seconds = undefined) {
    if (ch.freed || ch.paused || ch.anim < 0) return;
    if (seconds == undefined) seconds = min(delta_time / 1000000, 0.25);
    if (ch.old != undefined) {
        ch.mix_at += abs(seconds);
        ch.dirty = true;
        if (ch.mix_at >= ch.mix_long) ch.old = undefined;
        else if (ch.old.anim >= 0) {
            var b = ch.pack.anim[ch.old.anim];
            ch.old.at += seconds * ch.rate * b.rate;
            ch.old.at = ch.old.looping ? __cutout_wrap(ch.old.at, b.n) : clamp(ch.old.at, 0, b.n - 0.00001);
        }
    }
    if (ch.done) return;
    var a = ch.pack.anim[ch.anim], n = a.n, step = clamp(seconds * ch.rate * a.rate, -10000, 10000), serial = ch.serial, to, f, g, over;
    if (step == 0) return;
    if (ch.smooth) ch.dirty = true;
    to = ch.at + step;
    // one frame after the other, so no event is left out
    repeat (10001) {
        f = __cutout_frame(ch.at, n);
        g = floor(to + 0.000001);   // whole numbers: GameMaker takes two numbers less than 0.00001 apart for equal
        if (step > 0 ? g <= f : g >= f) {
            ch.at = to;
            return;
        }
        ch.dirty = true;
        g = step > 0 ? f + 1 : f - 1;
        over = g >= n || g < 0;
        if (over && (!ch.looping || array_length(ch.queue) > 0)) {
            // the animation is over
            var rest = step > 0 ? to - n : to;
            ch.at = step > 0 ? n - 0.00001 : 0;
            ch.done = true;
            if (ch.on_end != undefined) {
                ch.on_end(ch, a.name);
                if (ch.serial != serial) return;
            }
            if (array_length(ch.queue) == 0) return;
            var next = array_shift(ch.queue);
            __cutout_start(ch, next[0], next[1], next[2]);
            if (ch.serial != serial + 1) return;
            serial = ch.serial;
            rest /= a.rate;
            a = ch.pack.anim[ch.anim];
            n = a.n;
            to = ch.at + rest * a.rate;
            continue;
        }
        if (over) {
            g = step > 0 ? 0 : n - 1;
            to += step > 0 ? -n : n;
        }
        ch.at = step > 0 ? g : g + 0.999997;
        if (over && ch.on_loop != undefined) {
            ch.on_loop(ch, a.name);
            if (ch.serial != serial) return;
        }
        __cutout_emit(ch, g, serial);
        if (ch.serial != serial) return;
    }
}

/// Sends the events of a frame.
function __cutout_emit(ch, frame, serial) {
    if (ch.on_event == undefined) return;
    var list = ch.pack.anim[ch.anim].frames[frame].ev;
    if (list == undefined) return;
    for (var i = 0; i < array_length(list); i++) {
        ch.on_event(ch, list[i][0], list[i][1]);
        if (ch.serial != serial || ch.on_event == undefined) return;
    }
}

/// Calls a function when something happens; `undefined` stops that. `what`:
/// "event": function(ch, name, data) for the events placed in the editor; "loop": function(ch, animation) at the end of each round; "end": function(ch, animation) when an animation is over.
/// The function may play another animation or destroy the character.
function cutout_on(ch, what, fn) {
    switch (what) {
        case "event": ch.on_event = fn; return true;
        case "loop": ch.on_loop = fn; return true;
        case "end": ch.on_end = fn; return true;
    }
    return __cutout_error("there is nothing called '" + string(what) + "': use event, loop or end");
}

/// The name of the animation that plays, or "".
function cutout_get_animation(ch) {
    return ch.anim < 0 ? "" : ch.pack.anim[ch.anim].name;
}

/// The number of the frame that shows, or -1. The first one is 0.
function cutout_get_frame(ch) {
    return ch.anim < 0 ? -1 : __cutout_frame(ch.at, ch.pack.anim[ch.anim].n);
}

/// The place in the animation, in seconds.
function cutout_get_time(ch) {
    return ch.anim < 0 ? 0 : min(ch.at, ch.pack.anim[ch.anim].n) / ch.pack.anim[ch.anim].rate;
}

/// Whether an animation that does not loop is over.
function cutout_is_done(ch) {
    return ch.done;
}

/// Facts about an animation of a package: { frames, rate, seconds, loop }, or undefined.
function cutout_get_animation_info(pack, animation) {
    var i = __cutout_find(pack.anims, animation);
    if (i < 0) return undefined;
    var a = pack.anim[i];
    return { frames: a.n, rate: a.rate, seconds: a.n / a.rate, loop: a.loop };
}

// ---- looks --------------------------------------------------------------------------------------

/// Puts a skin on. "" takes it off. Returns false when there is none with that name.
function cutout_set_skin(ch, skin) {
    var i = skin == "" ? -1 : __cutout_find(ch.pack.skins, skin);
    if (skin != "" && i < 0) return __cutout_error("there is no skin '" + string(skin) + "' in this package");
    ch.skin = i;
    ch.look = undefined;
    ch.dirty = true;
    return true;
}

/// Shows one variant of a part, whatever the skin says. "" is the part's own picture.
function cutout_set_variant(ch, part, variant) {
    var p = __cutout_part(ch, part), v;
    if (p < 0) return false;
    v = variant == "" ? -1 : __cutout_variant(ch.pack, p, variant);
    if (variant != "" && v < 0) return __cutout_error("the part '" + string(part) + "' has no variant '" + string(variant) + "'");
    ch.over[p] = v;
    ch.look = undefined;
    ch.dirty = true;
    return true;
}

/// Goes back to what the skin says, for one part or ("") for all.
function cutout_clear_variant(ch, part = "") {
    var p = -1, i;
    if (part != "") {
        p = __cutout_part(ch, part);
        if (p < 0) return false;
    }
    for (i = 0; i < ch.pack.part_count; i++) if (p < 0 || i == p) ch.over[i] = -2;
    ch.look = undefined;
    ch.dirty = true;
    return true;
}

/// Hides a part, or shows it again as the skin says.
function cutout_part_set_visible(ch, part, show) {
    var p = __cutout_part(ch, part);
    if (p < 0) return false;
    ch.hide[p] = !show;
    ch.look = undefined;
    ch.dirty = true;
    return true;
}

function __cutout_part(ch, part) {
    var p = __cutout_find(ch.pack.parts, part);
    if (p < 0) __cutout_error("there is no part '" + string(part) + "' in this package");
    return p;
}

function __cutout_get_look(ch) {
    if (ch.look == undefined) ch.look = __cutout_look(ch.pack, ch.skin, ch.over, ch.hide);
    return ch.look;
}

// ---- the pose of now ----------------------------------------------------------------------------

/// The pose without moved parts. It belongs to the file or to the character's work space: don't change it.
function __cutout_mixed(ch) {
    var pose, b;
    ch.shared = true;
    ch.work_new ??= { n: 0, d: [], plain: undefined, mv: undefined, mt: undefined };
    pose = __cutout_pose_at(ch, ch.anim, ch.at, ch.looping, ch.work_new);
    if (ch.old == undefined) return pose;
    ch.shared = false;
    ch.work ??= { n: 0, d: [], plain: undefined, mv: undefined, mt: undefined };
    ch.work_old ??= { n: 0, d: [], plain: undefined, mv: undefined, mt: undefined };
    b = ch.old.anim < 0 ? ch.old.pose : __cutout_pose_at(ch, ch.old.anim, ch.old.at, ch.old.looping, ch.work_old);
    return __cutout_between(ch.work, b, pose, clamp(ch.mix_at / ch.mix_long, 0, 1), false);
}

function __cutout_pose_at(ch, index, at, looping, work) {
    var a = ch.pack.anim[index], f = __cutout_frame(at, a.n), t = at - f, g;
    if (!ch.smooth || t < 0.001) return a.frames[f];
    g = f + 1;
    if (g >= a.n) {
        if (!looping) return a.frames[f];
        g = 0;
    }
    ch.shared = false;
    return __cutout_between(work, a.frames[f], a.frames[g], min(t, 1), true);
}

/// The pose of now with everything in it, or undefined when nothing plays.
function __cutout_now(ch) {
    if (ch.anim < 0 || ch.freed || ch.pack.freed) return undefined;
    if (!ch.dirty && ch.pose != undefined) return ch.pose;
    var pose = __cutout_mixed(ch);
    if (array_length(ch.moved) > 0) {
        pose = __cutout_pose_copy(pose);
        for (var i = 0; i < array_length(ch.moved); i++) __cutout_apply(pose, ch.moved[i]);
        ch.shared = false;
    }
    ch.pose = pose;
    ch.dirty = false;
    if (ch.live != undefined) ch.live.fresh = false;
    return pose;
}

/// Moves a part, or a list of parts as one piece, on top of the animation: aim an arm, turn a head. Use it again to change it; without numbers it ends.
/// The pieces turn and grow around the pivot of the first part. `dx` and `dy` are pixels of the canvas, `turn` degrees (counterclockwise, as image_angle).
/// The file does not say which part hangs on which, so name every part that has to go along.
function cutout_part_move(ch, parts, dx = 0, dy = 0, turn = 0, grow = 1) {
    if (!is_array(parts)) parts = [parts];
    var list = [], i, p;
    if (array_length(parts) == 0) return __cutout_error("no part was named");
    for (i = 0; i < array_length(parts); i++) {
        p = __cutout_part(ch, parts[i]);
        if (p < 0) return false;
        array_push(list, p);
    }
    p = -1;
    for (i = 0; i < array_length(ch.moved); i++) if (ch.moved[i].parts[0] == list[0]) p = i;
    if (dx == 0 && dy == 0 && turn == 0 && grow == 1) {
        if (p >= 0) array_delete(ch.moved, p, 1);
        ch.dirty = ch.dirty || p >= 0;
        return true;
    }
    var m = { parts: list, dx: dx, dy: dy, turn: turn, grow: grow };
    if (p >= 0) ch.moved[p] = m;
    else array_push(ch.moved, m);
    ch.dirty = true;
    return true;
}

function __cutout_apply(pose, m) {
    var d = pose.d, i, k, c = cos(m.turn * __CUTOUT_RAD), s = sin(m.turn * __CUTOUT_RAD), px, py, ax, ay, first = -1;
    for (i = 0; i < pose.n && first < 0; i++) if (d[i * __CUTOUT_ROW] == m.parts[0]) first = i * __CUTOUT_ROW;
    if (first < 0) return;
    px = d[first + 1];
    py = d[first + 2];
    for (i = 0; i < pose.n; i++) {
        k = i * __CUTOUT_ROW;
        if (!array_contains(m.parts, d[k])) continue;
        ax = (d[k + 1] - px) * m.grow;
        ay = (d[k + 2] - py) * m.grow;
        d[k + 1] = px + ax * c + ay * s + m.dx;
        d[k + 2] = py - ax * s + ay * c + m.dy;
        d[k + 3] -= m.turn;
        d[k + 6] *= m.grow;
        d[k + 7] *= m.grow;
    }
}

/// Where a part is now in the room: { x, y, angle, xscale, yscale, alpha, visible }, or undefined. x and y are its pivot.
/// The numbers fit `draw_sprite_ext`, to draw something of your own there. Empty parts made in the editor are good for this.
function cutout_part_get(ch, part) {
    var p = __cutout_part(ch, part), pose, d, k, i, w;
    if (p < 0) return undefined;
    pose = __cutout_now(ch);
    if (pose == undefined) return undefined;
    d = pose.d;
    for (i = 0; i < pose.n; i++) {
        k = i * __CUTOUT_ROW;
        if (d[k] != p) continue;
        w = __cutout_world(ch, array_create(16, 0));
        return {
            x: d[k + 1] * w[0] + d[k + 2] * w[4] + w[12], y: d[k + 1] * w[1] + d[k + 2] * w[5] + w[13],
            angle: ch.angle - d[k + 3] * (ch.xscale * ch.yscale < 0 ? -1 : 1), xscale: d[k + 6] * ch.xscale, yscale: d[k + 7] * ch.yscale, alpha: d[k + 8] * ch.alpha,
            visible: __cutout_part_shows(ch, p, d[k + 13])
        };
    }
    return undefined;
}

function __cutout_part_shows(ch, part, state) {
    return __cutout_shows(ch.pack, __cutout_get_look(ch), part, state) != -2;
}

/// A point of the canvas in the room: [x, y].
function cutout_canvas_to_room(ch, xx, yy) {
    var w = __cutout_world(ch, array_create(16, 0));
    return [xx * w[0] + yy * w[4] + w[12], xx * w[1] + yy * w[5] + w[13]];
}

/// The box around all that is drawn now: [left, top, right, bottom] in the room, or undefined when nothing shows. With a part's name, only around that part.
function cutout_get_bounds(ch, part = "") {
    var box = [infinity, infinity, -infinity, -infinity], p = -1;
    if (part != "") {
        p = __cutout_part(ch, part);
        if (p < 0) return undefined;
    }
    __cutout_shapes(ch, p, method({ box: box, w: __cutout_world(ch, array_create(16, 0)) }, function(_part, _shape) {
        var at = _shape.at, i, xx, yy;
        for (i = 0; i < array_length(at); i += 2) {
            xx = at[i] * w[0] + at[i + 1] * w[4] + w[12];
            yy = at[i] * w[1] + at[i + 1] * w[5] + w[13];
            box[0] = min(box[0], xx);
            box[1] = min(box[1], yy);
            box[2] = max(box[2], xx);
            box[3] = max(box[3], yy);
        }
        return false;
    }));
    return box[2] < box[0] ? undefined : box;
}

/// The name of the part in front at a point of the room, or "". It looks at the shape of the pictures and meshes, not at their pixels.
function cutout_part_at(ch, xx, yy) {
    var w = __cutout_world(ch, array_create(16, 0)), det = w[0] * w[5] - w[1] * w[4], find;
    if (abs(det) * 1000000 < 1) return "";
    xx -= w[12];
    yy -= w[13];
    find = { got: -1, px: (xx * w[5] - yy * w[4]) / det, py: (yy * w[0] - xx * w[1]) / det };
    __cutout_shapes(ch, -1, method(find, function(_part, _shape) {
        var at = _shape.at, idx = _shape.idx, i, a, b, c, d1, d2, d3;
        for (i = 0; i < array_length(idx); i += 3) {
            a = idx[i] * 2;
            b = idx[i + 1] * 2;
            c = idx[i + 2] * 2;
            d1 = (at[b] - at[a]) * (py - at[a + 1]) - (at[b + 1] - at[a + 1]) * (px - at[a]);
            d2 = (at[c] - at[b]) * (py - at[b + 1]) - (at[c + 1] - at[b + 1]) * (px - at[b]);
            d3 = (at[a] - at[c]) * (py - at[c + 1]) - (at[a + 1] - at[c + 1]) * (px - at[c]);
            if ((d1 >= 0 && d2 >= 0 && d3 >= 0) || (d1 <= 0 && d2 <= 0 && d3 <= 0)) {
                got = _part;
                return true;
            }
        }
        return false;
    }));
    return find.got < 0 ? "" : ch.pack.parts.names[find.got];
}

/// Goes through the shapes that show, front to back, until the function returns true.
function __cutout_shapes(ch, only, fn) {
    var pose = __cutout_now(ch), order, look, i, r, k, p, v, d, m = array_create(6, 0), pack = ch.pack;
    if (pose == undefined) return;
    look = __cutout_get_look(ch);
    order = __cutout_order(pack, look, pose);
    d = pose.d;
    for (i = array_length(order) - 1; i >= 0; i--) {
        r = order[i];
        k = r * __CUTOUT_ROW;
        p = d[k];
        if ((only >= 0 && p != only) || d[k + 8] * 10000 < 1) continue;
        v = __cutout_shows(pack, look, p, d[k + 13]);
        if (v == -2) continue;
        __cutout_matrix(d, k, v < 0 ? 0 : pack.vr[v], m);
        if (fn(p, __cutout_shape(pack, pose, r, p, v, m))) return;
    }
}
