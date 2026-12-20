// GMCutoutPlayer: drawing. Names that start with __cutout are private.
//
// A frame of an animation becomes a frozen vertex buffer the first time it is drawn, and every character with the same look uses it: one draw call each.
// Characters that mix, move smoothly or have moved parts get triangles of their own, written again when their pose changes.

/// Draws a character. Call it in a Draw event.
function cutout_draw(ch) {
    static one = [undefined];
    one[0] = ch;
    cutout_draw_list(one);
    one[0] = undefined;
}

/// Draws many characters, in the order of the array. It is faster than drawing them one by one.
/// A shader that is set stays in use: the pictures have their colours multiplied by alpha, and colour and alpha of the character come in the uniform `u_cutout_tint`.
function cutout_draw_list(list) {
    static sampler = shader_get_sampler_index(shd_cutoutplayer_mask, "u_cutout_mask");
    static mine = [shader_get_uniform(shd_cutoutplayer, "u_cutout_tint"), shader_get_uniform(shd_cutoutplayer_mask, "u_cutout_tint")];
    static world = array_create(16, 0);
    var n = array_length(list), i, j, ch, pack, data, seg, s, colour = -1, alpha = -1, u_tint = -1, now = -1, filter = -1, tint_for = -1;
    var own = shader_current() == -1, before = matrix_get(matrix_world), plain = __cutout_is_identity(before), blend = gpu_get_blendmode_ext_sepalpha(), old_filter = gpu_get_tex_filter(), changed = false;
    if (!own) u_tint = shader_get_uniform(shader_current(), "u_cutout_tint");
    gpu_set_blendmode_ext(bm_one, bm_inv_src_alpha);
    for (i = 0; i < n; i++) {
        ch = list[i];
        pack = ch.pack;
        if (ch.freed || ch.alpha <= 0 || ch.anim < 0) continue;
        if (pack.state != 1) if (!cutout_is_ready(pack)) continue;
        data = __cutout_triangles(ch);
        if (data == undefined) continue;
        seg = data.seg;
        if (array_length(seg) == 0) continue;
        if (own) {
            s = pack.masks ? 1 : 0;
            if (s != now) {
                shader_set(s == 1 ? shd_cutoutplayer_mask : shd_cutoutplayer);
                now = s;
                u_tint = mine[s];
                tint_for = -1;
            }
        }
        if (pack.filter != filter) {
            filter = pack.filter;
            gpu_set_tex_filter(filter);
        }
        if (u_tint != -1) if (tint_for != 1 || ch.colour != colour || ch.alpha != alpha) {
            colour = ch.colour;
            alpha = ch.alpha;
            tint_for = 1;
            shader_set_uniform_f(u_tint, colour_get_red(colour) / 255, colour_get_green(colour) / 255, colour_get_blue(colour) / 255, min(alpha, 1));
        }
        __cutout_world(ch, world);
        matrix_set(matrix_world, plain ? world : matrix_multiply(world, before));
        changed = true;
        for (j = 0; j < array_length(seg); j++) {
            if (now == 1) texture_set_stage(sampler, pack.page_tex[seg[j][2]]);
            vertex_submit(seg[j][0], pr_trianglelist, pack.page_tex[seg[j][1]]);
        }
    }
    if (changed) matrix_set(matrix_world, before);
    if (own && now >= 0) shader_reset();
    if (filter != -1) gpu_set_tex_filter(old_filter);
    gpu_set_blendmode_ext_sepalpha(blend);
}

function __cutout_is_identity(m) {
    for (var i = 0; i < 16; i++) if (m[i] != (i mod 5 == 0 ? 1 : 0)) return false;
    return true;
}

/// Writes the way from the canvas to the room into a matrix.
function __cutout_world(ch, m) {
    var a = ch.angle * __CUTOUT_RAD, c = cos(a), s = sin(a), xs = ch.xscale, ys = ch.yscale, ox = ch.pack.ox, oy = ch.pack.oy;
    m[0] = c * xs;
    m[1] = -s * xs;
    m[4] = s * ys;
    m[5] = c * ys;
    m[10] = 1;
    m[12] = ch.x - ox * m[0] - oy * m[4];
    m[13] = ch.y - ox * m[1] - oy * m[5];
    m[14] = gpu_get_depth();
    m[15] = 1;
    return m;
}

/// The vertex buffers of a character's pose: shared ones, or its own.
function __cutout_triangles(ch) {
    var pose = __cutout_now(ch), look, live;
    if (pose == undefined) return undefined;
    look = __cutout_get_look(ch);
    if (ch.shared) return __cutout_shared(ch.pack, look, ch.anim, cutout_get_frame(ch));
    live = ch.live;
    if (live == undefined) {
        live = { vb: [], seg: [], n: 0, fresh: false, look: undefined };
        ch.live = live;
    }
    if (!live.fresh || live.look != look) {
        __cutout_build(ch.pack, look, pose, live);
        live.fresh = true;
        live.look = look;
    }
    return live;
}

/// The frozen triangles of one frame in one look. They are made the first time, and the ones not used for longest go when there are too many.
function __cutout_shared(pack, look, anim, frame) {
    var e = look.frames[anim][frame], g, n, i;
    if (e != undefined) {
        e.used = current_time;
        return e;
    }
    g = __cutout_global();
    e = { vb: [], seg: [], n: 0, bytes: 0, used: current_time, look: look, anim: anim, frame: frame, pack: pack };
    n = __cutout_build(pack, look, pack.anim[anim].frames[frame], e);
    for (i = 0; i < e.n; i++) vertex_freeze(e.vb[i]);
    e.bytes = n * (pack.masks ? 36 : 20) + 64;
    look.frames[anim][frame] = e;
    g.bytes += e.bytes;
    array_push(__cutout_cache(), e);
    if (g.bytes > g.limit) __cutout_trim(e);
    return e;
}

function __cutout_cache() {
    static list = [];
    return list;
}

function __cutout_trim(keep) {
    var g = __cutout_global(), list = __cutout_cache(), i, n = array_length(list), left = [];
    array_sort(list, function(_a, _b) { return _a.used - _b.used; });
    for (i = 0; i < n; i++) {
        if (g.bytes > g.limit * 0.75 && list[i] != keep) __cutout_forget_one(list[i]);
        else array_push(left, list[i]);
    }
    array_resize(list, 0);
    array_copy(list, 0, left, 0, array_length(left));
}

function __cutout_forget_one(e) {
    for (var i = 0; i < array_length(e.vb); i++) vertex_delete_buffer(e.vb[i]);
    __cutout_global().bytes -= e.bytes;
    e.look.frames[e.anim][e.frame] = undefined;
    e.vb = [];
    e.seg = [];
}

/// Deletes the shared triangles of a package.
function __cutout_forget(pack, _all) {
    var list = __cutout_cache(), i;
    for (i = array_length(list) - 1; i >= 0; i--) if (list[i].pack == pack) {
        __cutout_forget_one(list[i]);
        array_delete(list, i, 1);
    }
    pack.looks = {};
}

/// Makes the triangles of an animation now instead of when each frame is first drawn, for example while a level loads. Without names: all animations, no skin.
function cutout_prepare(pack, animation = "", skin = "") {
    if (!cutout_is_ready(pack)) return __cutout_error("the pictures of the package have not arrived yet");
    var a = animation == "" ? -1 : __cutout_find(pack.anims, animation), s = skin == "" ? -1 : __cutout_find(pack.skins, skin), look, i, k;
    if (animation != "" && a < 0) return __cutout_error("there is no animation '" + string(animation) + "' in this package");
    if (skin != "" && s < 0) return __cutout_error("there is no skin '" + string(skin) + "' in this package");
    look = __cutout_look(pack, s, array_create(pack.part_count, -2), array_create(pack.part_count, false));
    for (i = 0; i < array_length(pack.anim); i++) if (a < 0 || a == i) for (k = 0; k < pack.anim[i].n; k++) __cutout_shared(pack, look, i, k);
    return true;
}

/// How much graphics memory the shared triangles of all packages may take, in bytes. It starts at 64 MB.
function cutout_set_cache_limit(bytes) {
    __cutout_global().limit = max(0, bytes);
}

/// What the library holds now: { packs, frames, bytes }. `bytes` is the memory of the shared triangles.
function cutout_get_usage() {
    var g = __cutout_global();
    return { packs: array_length(g.packs), frames: array_length(__cutout_cache()), bytes: g.bytes };
}

/// Draws the edges of every shape and the pivots of all parts, to look for mistakes.
function cutout_draw_debug(ch) {
    var pose = __cutout_now(ch), w, i, k, d, box, old = draw_get_colour();
    if (pose == undefined) return;
    w = __cutout_world(ch, array_create(16, 0));
    draw_set_colour(c_lime);
    __cutout_shapes(ch, -1, method({ w: w }, function(_part, _shape) {
        var at = _shape.at, idx = _shape.idx, t, e, a, b;
        for (t = 0; t < array_length(idx); t += 3) for (e = 0; e < 3; e++) {
            a = idx[t + e] * 2;
            b = idx[t + (e + 1) mod 3] * 2;
            draw_line(at[a] * w[0] + at[a + 1] * w[4] + w[12], at[a] * w[1] + at[a + 1] * w[5] + w[13], at[b] * w[0] + at[b + 1] * w[4] + w[12], at[b] * w[1] + at[b + 1] * w[5] + w[13]);
        }
        return false;
    }));
    draw_set_colour(c_red);
    d = pose.d;
    for (i = 0; i < pose.n; i++) {
        k = i * __CUTOUT_ROW;
        draw_circle(d[k + 1] * w[0] + d[k + 2] * w[4] + w[12], d[k + 1] * w[1] + d[k + 2] * w[5] + w[13], 3, false);
    }
    box = cutout_get_bounds(ch);
    draw_set_colour(c_yellow);
    if (box != undefined) draw_rectangle(box[0], box[1], box[2], box[3], true);
    draw_set_colour(old);
}
