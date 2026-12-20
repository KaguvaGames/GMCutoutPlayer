// GMCutoutPlayer: reading .spla packages (format version 1) and putting their pictures on one page.
// Names that start with __cutout are private.
//
// docs/FORMAT.md describes the file. It is turned into flat arrays once, so playing does not touch names.

#macro CUTOUT_VERSION "1.0.0"

// One part in one frame is a row of 16 numbers:
// 0 part, 1 x, 2 y, 3 rotation, 4 skew x, 5 skew y, 6 scale x, 7 scale y, 8 opacity, 9 red, 10 green, 11 blue, 12 depth, 13 state, 14 next state, 15 state mix
#macro __CUTOUT_ROW 16
#macro __CUTOUT_RAD 0.017453292519943295
#macro __CUTOUT_BIGGEST 268435456

/// Settings and the last error, shared by the whole library.
function __cutout_global() {
    static g = { error: "", packs: [], bytes: 0, limit: 67108864, files: 0 };
    return g;
}

/// The reason the last call failed, as a sentence ("" when it worked).
function cutout_get_error() {
    return __cutout_global().error;
}

function __cutout_fail(text) {
    throw { cutout: true, message: text };
}

function __cutout_error(text) {
    __cutout_global().error = text;
    return false;
}

function __cutout_warn(pack, text) {
    if (array_length(pack.warnings) < 50 && !array_contains(pack.warnings, text)) array_push(pack.warnings, text);
}

// ---- small helpers ------------------------------------------------------------------------------

function __cutout_web() {
    static yes = os_browser != browser_not_a_browser;
    return yes;
}

function __cutout_num(s, key, def) {
    var v = s[$ key];
    if (!is_numeric(v)) return def;
    v = real(v);
    return is_nan(v) || is_infinity(v) ? def : v;
}

function __cutout_str(s, key, def) {
    var v = s[$ key];
    return is_string(v) && v != "" ? v : def;
}

function __cutout_list(s, key) {
    var v = s[$ key];
    return is_array(v) ? v : [];
}

/// -1 when the field is missing, else 0 or 1.
function __cutout_flag(s, key) {
    var v = s[$ key];
    if (is_bool(v) || is_numeric(v)) return v ? 1 : 0;
    return -1;
}

/// Place of a name in a group, or -1: first the exact id, then the exact key, then the shown name in any case.
function __cutout_find(group, name) {
    if (!is_string(name)) return -1;
    var k = "k:" + name, v = group.found[$ k];
    if (v != undefined) return v;
    v = array_get_index(group.ids, name);
    if (v < 0) v = array_get_index(group.keys, name);
    if (v < 0) {
        var low = string_lower(name), n = array_length(group.names);
        for (var i = 0; i < n && v < 0; i++) if (string_lower(group.names[i]) == low) v = i;
    }
    if (v >= 0) group.found[$ k] = v;
    return v;
}

function __cutout_group() {
    return { ids: [], keys: [], names: [], found: {} };
}

function __cutout_group_add(group, s, what, index) {
    if (!is_struct(s)) __cutout_fail(what + " " + string(index) + " is damaged");
    var key = __cutout_str(s, "key", ""), name = __cutout_str(s, "name", ""), own = __cutout_str(s, "id", key != "" ? key : name);
    if (own == "") __cutout_fail(what + " " + string(index) + " has no name");
    array_push(group.ids, own);
    array_push(group.keys, key != "" ? key : own);
    array_push(group.names, name != "" ? name : (key != "" ? key : own));
}

// ---- loading ------------------------------------------------------------------------------------

/// Loads a .spla package from a file. Returns the package, or `undefined` (see `cutout_get_error`).
/// In a browser its pictures arrive a moment later: see `cutout_is_ready`.
function cutout_load(file) {
    var g = __cutout_global(), b, pack;
    g.error = "";
    if (!is_string(file) || !file_exists(file)) {
        g.error = "there is no file '" + string(file) + "'";
        return undefined;
    }
    b = buffer_load(file);
    if (b < 0) {
        g.error = "the file '" + file + "' can't be read";
        return undefined;
    }
    pack = cutout_load_buffer(b);
    buffer_delete(b);
    if (pack == undefined) g.error = file + ": " + g.error;
    return pack;
}

/// Loads a .spla package that is already in a buffer, for example after a download. The buffer stays yours and can be deleted at once.
/// `size` -1 means up to the end of the buffer.
function cutout_load_buffer(buffer, offset = 0, size = -1) {
    var g = __cutout_global(), pack = undefined, list, e, root, text;
    g.error = "";
    if (!buffer_exists(buffer)) {
        g.error = "this is not a buffer";
        return undefined;
    }
    if (size < 0) size = buffer_get_size(buffer) - offset;
    if (offset < 0 || size < 1 || offset + size > buffer_get_size(buffer)) {
        g.error = "this part of the buffer is empty";
        return undefined;
    }
    try {
        list = __cutout_zip_list(buffer, offset, size);
        e = __cutout_zip_open(buffer, list, "manifest.json");
        if (e == undefined) __cutout_fail("manifest.json is missing: this is not a .spla package");
        text = __cutout_text(e[0], e[1], e[2]);
        if (e[3]) buffer_delete(e[0]);
        root = __cutout_json(text);
        if (root == undefined) __cutout_fail("manifest.json is damaged");
        pack = __cutout_read(root);
        __cutout_pictures(pack, buffer, list);
    }
    catch (err) {
        var known = is_struct(err) && err[$ "cutout"] != undefined;
        g.error = known ? err.message : "the package is damaged (" + (is_struct(err) ? string(err[$ "message"]) : string(err)) + ")";
        if (pack != undefined) __cutout_drop(pack);
        return undefined;
    }
    array_push(g.packs, pack);
    cutout_is_ready(pack);
    if (pack.state < 0) {
        cutout_free(pack);
        return undefined;
    }
    return pack;
}

/// json_parse that gives undefined for damaged text, with a way round a fault of the browser runner, which hides fields called like built-in variables.
function __cutout_json(text) {
    static hides = undefined;
    var root = undefined, i;
    try {
        root = json_parse(text);
    }
    catch (_bad) {
        return undefined;
    }
    if (hides == undefined) {
        hides = false;
        var names = ["x", "y", "id", "visible", "name", "key", "data", "index", "version", "format", "width", "height", "part", "parts", "state", "states", "loop", "rotation", "opacity", "source", "mask", "mesh", "u", "v"];
        for (i = 0; i < array_length(names); i++) {
            // two steps: the compiler stops at an accessor right behind a call
            var one = json_parse("{\"" + names[i] + "\":7}");
            if (one[$ names[i]] != 7) hides = true;
        }
    }
    if (hides) __cutout_repair(root);
    return root;
}

/// Stores the hidden fields again, under their names.
function __cutout_repair(v) {
    var i, n, f, names;
    if (is_array(v)) {
        n = array_length(v);
        for (i = 0; i < n; i++) if (is_struct(v[i]) || is_array(v[i])) __cutout_repair(v[i]);
        return;
    }
    if (!is_struct(v)) return;
    names = struct_get_names(v);
    n = array_length(names);
    for (i = 0; i < n; i++) {
        f = v[$ names[i]];
        if (f == undefined) {
            var search = { wanted: names[i], got: undefined };
            struct_foreach(v, method(search, function(_n, _v) { if (_n == wanted) got = _v; }));
            f = search.got;
            if (f != undefined) {
                struct_remove(v, names[i]);
                v[$ names[i]] = f;
            }
        }
        if (is_struct(f) || is_array(f)) __cutout_repair(f);
    }
}

/// Turns the manifest into a package of flat arrays.
function __cutout_read(root) {
    var i, k, s, v, n, list, canvas;
    if (!is_struct(root)) __cutout_fail("manifest.json is damaged");
    if (root[$ "format"] != "spla") __cutout_fail("manifest.json does not belong to a .spla package");
    v = root[$ "version"];
    if (!is_numeric(v)) __cutout_fail("the package does not say its format version");
    if (v != 1) __cutout_fail("this package has format version " + string(v) + ", and only version 1 is known");
    canvas = root[$ "canvas"];
    if (!is_struct(canvas)) __cutout_fail("the package has no canvas");
    var pack = {
        name: __cutout_str(root, "name", ""), width: __cutout_num(canvas, "width", 0), height: __cutout_num(canvas, "height", 0), ox: 0, oy: 0, state: 0, filter: true, warnings: [], freed: false,
        parts: __cutout_group(), part_count: 0, pw: [], ph: [], px: [], py: [], order: [], shown: [], img: [], empty: [], mesh: [], mask: [], pad: [],
        variants: __cutout_group(), vpart: [], vw: [], vh: [], vx: [], vy: [], vr: [], vz: [], vimg: [],
        states: __cutout_group(), spart: [], skins: __cutout_group(), skin: [],
        anims: __cutout_group(), anim: [],
        images: [], image_find: {}, pages: [], page_tex: [], masks: false, looks: {}, wait: 0, part_find: {}
    };
    if (!(pack.width > 0 && pack.height > 0)) __cutout_fail("the size of the canvas is wrong");
    pack.ox = pack.width / 2;
    pack.oy = pack.height / 2;

    // parts
    list = __cutout_list(root, "parts");
    n = array_length(list);
    if (n > 4096) __cutout_fail("the package has too many parts");
    for (i = 0; i < n; i++) {
        s = list[i];
        __cutout_group_add(pack.parts, s, "part", i);
        pack.pw[i] = max(0, __cutout_num(s, "width", 0));
        pack.ph[i] = max(0, __cutout_num(s, "height", 0));
        v = s[$ "pivot"];
        pack.px[i] = is_struct(v) ? __cutout_num(v, "x", pack.pw[i] / 2) : pack.pw[i] / 2;
        pack.py[i] = is_struct(v) ? __cutout_num(v, "y", pack.ph[i] / 2) : pack.ph[i] / 2;
        pack.order[i] = clamp(round(__cutout_num(s, "drawOrder", 0)), -100000, 100000);
        pack.shown[i] = __cutout_flag(s, "visible") != 0;
        pack.empty[i] = s[$ "kind"] == "empty" || __cutout_flag(s, "transformOnly") == 1;
        pack.mask[i] = -1;
        pack.pad[i] = 0;
        pack.img[i] = pack.empty[i] ? -1 : __cutout_image(pack, __cutout_str(s, "asset", ""));
        pack.mesh[i] = pack.empty[i] ? undefined : __cutout_mesh(pack, s[$ "mesh"], i);
    }
    pack.part_count = n;
    for (i = 0; i < n; i++) {
        v = list[i][$ "mask"];
        if (!is_struct(v) || pack.empty[i]) continue;
        k = __cutout_find(pack.parts, v[$ "source"]);
        // A mask that can't be found hides the part, as an empty mask does.
        pack.mask[i] = k < 0 ? -2 : k;
        if (k < 0) __cutout_warn(pack, "the mask of part '" + pack.parts.names[i] + "' is missing");
        pack.pad[i] = clamp(__cutout_num(v, "padding", 0), 0, 64);
        pack.masks = true;
    }

    // part variants
    list = __cutout_list(root, "variants");
    for (i = 0; i < array_length(list); i++) {
        s = list[i];
        __cutout_group_add(pack.variants, s, "variant", i);
        k = __cutout_find(pack.parts, s[$ "part"]);
        if (k < 0) __cutout_warn(pack, "variant '" + pack.variants.names[i] + "' belongs to no part");
        pack.vpart[i] = k;
        pack.vw[i] = max(0, __cutout_num(s, "width", k < 0 ? 0 : pack.pw[k]));
        pack.vh[i] = max(0, __cutout_num(s, "height", k < 0 ? 0 : pack.ph[k]));
        pack.vx[i] = __cutout_num(s, "offsetX", 0);
        pack.vy[i] = __cutout_num(s, "offsetY", 0);
        pack.vr[i] = __cutout_num(s, "rotation", 0);
        pack.vz[i] = clamp(round(__cutout_num(s, "zOffset", 0)), -100000, 100000);
        pack.vimg[i] = __cutout_image(pack, __cutout_str(s, "asset", ""));
    }

    // sprite states
    list = __cutout_list(root, "states");
    for (i = 0; i < array_length(list); i++) {
        __cutout_group_add(pack.states, list[i], "state", i);
        pack.spart[i] = __cutout_find(pack.parts, list[i][$ "part"]);
    }

    // skins
    list = __cutout_list(root, "skins");
    for (i = 0; i < array_length(list); i++) {
        __cutout_group_add(pack.skins, list[i], "skin", i);
        pack.skin[i] = __cutout_read_skin(pack, list[i]);
    }

    // animations
    list = __cutout_list(root, "animations");
    for (i = 0; i < array_length(list); i++) {
        __cutout_group_add(pack.anims, list[i], "animation", i);
        pack.anim[i] = __cutout_read_animation(pack, list[i], pack.anims.names[i]);
    }
    return pack;
}

/// Number of a picture of the package, or -1 for no name. It is added to the list the first time.
function __cutout_image(pack, name, inset = 0) {
    if (name == "") return -1;
    var k = "k:" + name + (inset > 0 ? "|" + string_format(inset, 1, 3) : ""), v = pack.image_find[$ k];
    if (v != undefined) return v;
    v = array_length(pack.images);
    array_push(pack.images, { name: name, inset: inset, from: -1, w: 0, h: 0, page: 0, at_x: 0, at_y: 0, u0: 0, v0: 0, u1: 1, v1: 1, gutter: 2, sprite: -1 });
    pack.image_find[$ k] = v;
    return v;
}

/// { n, xy, uv, idx, tri } of a mesh, or undefined.
function __cutout_mesh(pack, s, part) {
    if (!is_struct(s)) return undefined;
    var corners = __cutout_list(s, "vertices"), indices = __cutout_list(s, "indices"), n = array_length(corners), m = array_length(indices), i, c, over = 0, pw = pack.pw[part], ph = pack.ph[part];
    var good = n >= 3 && m >= 3 && m mod 3 == 0 && n <= 65535 && m <= 600000, xy = array_create(good ? n * 2 : 0, 0), uv = array_create(good ? n * 2 : 0, 0), idx = array_create(good ? m : 0, 0);
    for (i = 0; i < n && good; i++) {
        c = corners[i];
        if (!is_struct(c)) {
            good = false;
            break;
        }
        xy[i * 2] = __cutout_num(c, "x", 0);
        xy[i * 2 + 1] = __cutout_num(c, "y", 0);
        uv[i * 2] = __cutout_num(c, "u", pw > 0 ? xy[i * 2] / pw : 0);
        uv[i * 2 + 1] = __cutout_num(c, "v", ph > 0 ? xy[i * 2 + 1] / ph : 0);
        over = max(over, -uv[i * 2] * pw, (uv[i * 2] - 1) * pw, -uv[i * 2 + 1] * ph, (uv[i * 2 + 1] - 1) * ph);
    }
    for (i = 0; i < m && good; i++) {
        c = indices[i];
        if (!is_numeric(c)) good = false;
        else if (c < 0 || c >= n) good = false;
        else idx[i] = floor(real(c));
    }
    if (!good) {
        __cutout_warn(pack, "the mesh of part '" + pack.parts.names[part] + "' is damaged: the part is shown without it");
        return undefined;
    }
    // Meshes may reach a little outside their picture: leave that much room around it on the page.
    if (over > 0.01 && pack.img[part] >= 0) pack.images[pack.img[part]].gutter = clamp(ceil(over) + 2, 2, 66);
    return { n: n, xy: xy, uv: uv, idx: idx, tri: m div 3 };
}

/// What a skin changes: shown (-1: no change), variant (-1: none) and the variant of each state.
function __cutout_read_skin(pack, s) {
    var n = pack.part_count, out = { shown: array_create(n, -1), variant: array_create(n, -1), states: array_create(array_length(pack.spart), -1) }, parts = s[$ "parts"];
    if (!is_struct(parts)) return out;
    var names = struct_get_names(parts), i, k, p, o, v, st, sn;
    for (i = 0; i < array_length(names); i++) {
        o = parts[$ names[i]];
        if (!is_struct(o)) continue;
        p = __cutout_find(pack.parts, names[i]);
        if (p < 0) {
            __cutout_warn(pack, "a skin changes the part '" + names[i] + "', which does not exist");
            continue;
        }
        out.shown[p] = __cutout_flag(o, "visible");
        out.variant[p] = __cutout_variant(pack, p, o[$ "variant"]);
        st = o[$ "states"];
        if (!is_struct(st)) continue;
        sn = struct_get_names(st);
        for (k = 0; k < array_length(sn); k++) {
            v = __cutout_state(pack, p, sn[k]);
            if (v >= 0) out.states[v] = __cutout_variant(pack, p, st[$ sn[k]]);
        }
    }
    return out;
}

/// A variant of one part by id, key or name, or -1.
function __cutout_variant(pack, part, name) {
    if (!is_string(name)) return -1;
    var g = pack.variants, n = array_length(g.ids), i, low;
    for (i = 0; i < n; i++) if (pack.vpart[i] == part && g.ids[i] == name) return i;
    for (i = 0; i < n; i++) if (pack.vpart[i] == part && g.keys[i] == name) return i;
    low = string_lower(name);
    for (i = 0; i < n; i++) if (pack.vpart[i] == part && string_lower(g.names[i]) == low) return i;
    return -1;
}

/// A sprite state by id, or by key or name within its part, or -1.
function __cutout_state(pack, part, name) {
    var g = pack.states, n = array_length(g.ids), i;
    if (is_numeric(name)) return name >= 0 && name < n ? floor(real(name)) : -1;
    if (!is_string(name)) return -1;
    for (i = 0; i < n; i++) if (g.ids[i] == name) return i;
    for (i = 0; i < n; i++) if (pack.spart[i] == part && (g.keys[i] == name || g.names[i] == name)) return i;
    return -1;
}

function __cutout_read_animation(pack, s, name) {
    var frames = __cutout_list(s, "frames"), n = array_length(frames), rate = __cutout_num(s, "fps", 24), out, i;
    if (rate <= 0) {
        rate = 24;
        __cutout_warn(pack, "animation '" + name + "' has no speed: 24 frames a second are used");
    }
    if (n == 0) __cutout_warn(pack, "animation '" + name + "' has no frames");
    out = { name: name, rate: min(rate, 1000), loop: __cutout_flag(s, "loop") != 0, n: n, frames: array_create(n, undefined) };
    for (i = 0; i < n; i++) {
        if (!is_struct(frames[i])) __cutout_fail("animation '" + name + "' is damaged at frame " + string(i));
        out.frames[i] = __cutout_read_frame(pack, frames[i], i);
    }
    return out;
}

/// One frame: { n, d: rows of numbers, plain: rows without skew, scale, tint, opacity or state, mv: moved mesh corners or undefined, mt: order of triangles or undefined, ev: events, src: frame in the editor }.
function __cutout_read_frame(pack, s, index) {
    var list = __cutout_list(s, "parts"), n = array_length(list), i, k, o = 0, p, v, f, m, find = pack.part_find, mesh = false, mv = array_create(n, undefined), mt = array_create(n, undefined), ev = undefined, d = array_create(n * __CUTOUT_ROW, 0), plain = array_create(n, false);
    for (i = 0; i < n; i++) {
        f = list[i];
        if (!is_struct(f)) continue;
        v = f[$ "part"];
        if (!is_string(v)) continue;
        p = find[$ "k:" + v];
        if (p == undefined) {
            p = __cutout_find(pack.parts, v);
            find[$ "k:" + v] = p;
            if (p < 0) __cutout_warn(pack, "an animation moves the part '" + v + "', which does not exist");
        }
        if (p < 0 || o >= 4096) continue;
        k = o * __CUTOUT_ROW;
        d[k] = p;
        d[k + 1] = __cutout_num(f, "x", 0);
        d[k + 2] = __cutout_num(f, "y", 0);
        d[k + 3] = __cutout_num(f, "rotation", 0);
        d[k + 4] = __cutout_num(f, "skewX", 0);
        d[k + 5] = __cutout_num(f, "skewY", 0);
        d[k + 6] = __cutout_num(f, "scaleX", 1);
        d[k + 7] = __cutout_num(f, "scaleY", 1);
        d[k + 8] = clamp(__cutout_num(f, "opacity", 1), 0, 1);
        d[k + 9] = 1;
        d[k + 10] = 1;
        d[k + 11] = 1;
        v = f[$ "tint"];
        if (is_array(v)) if (array_length(v) == 3) if (is_numeric(v[0]) && is_numeric(v[1]) && is_numeric(v[2])) {
            d[k + 9] = clamp(v[0], 0, 1);
            d[k + 10] = clamp(v[1], 0, 1);
            d[k + 11] = clamp(v[2], 0, 1);
        }
        v = f[$ "zOffset"];
        d[k + 12] = is_numeric(v) ? clamp(round(v), -100000, 100000) : 0;
        v = f[$ "state"];
        d[k + 13] = v == undefined ? -1 : __cutout_state(pack, p, v);
        v = f[$ "nextState"];
        d[k + 14] = v == undefined ? -1 : __cutout_state(pack, p, v);
        if (d[k + 14] >= 0) d[k + 15] = clamp(__cutout_num(f, "stateMix", 0), 0, 1);
        plain[o] = d[k + 4] == 0 && d[k + 5] == 0 && d[k + 6] == 1 && d[k + 7] == 1 && d[k + 8] == 1 && d[k + 9] + d[k + 10] + d[k + 11] == 3 && d[k + 13] < 0 && d[k + 14] < 0;
        m = pack.mesh[p];
        if (m != undefined) {
            v = f[$ "vertices"];
            if (is_array(v)) {
                mesh = true;
                mv[o] = __cutout_read_corners(v, m);
                if (mv[o] == undefined) __cutout_warn(pack, "a frame does not fit the mesh of part '" + pack.parts.names[p] + "'");
            }
            v = f[$ "triangleOrder"];
            if (is_array(v)) {
                mesh = true;
                mt[o] = __cutout_read_order(v, m);
                if (mt[o] == undefined) __cutout_warn(pack, "the order of the triangles of part '" + pack.parts.names[p] + "' is damaged");
            }
        }
        o++;
    }
    if (o < n) array_resize(d, o * __CUTOUT_ROW);
    list = __cutout_list(s, "events");
    for (i = 0; i < array_length(list); i++) {
        if (!is_struct(list[i])) continue;
        if (ev == undefined) ev = [];
        v = list[i][$ "data"];
        array_push(ev, [__cutout_str(list[i], "name", ""), is_string(v) ? v : (is_numeric(v) ? string(v) : "")]);
    }
    return { n: o, d: d, plain: plain, mv: mesh ? mv : undefined, mt: mesh ? mt : undefined, ev: ev, src: __cutout_num(s, "sourceFrame", index) };
}

function __cutout_read_corners(list, mesh) {
    var n = mesh.n, i, c, out;
    if (array_length(list) != n) return undefined;
    out = array_create(n * 2, 0);
    for (i = 0; i < n; i++) {
        c = list[i];
        if (!is_struct(c)) return undefined;
        out[i * 2] = __cutout_num(c, "x", mesh.xy[i * 2]);
        out[i * 2 + 1] = __cutout_num(c, "y", mesh.xy[i * 2 + 1]);
    }
    return out;
}

function __cutout_read_order(list, mesh) {
    var n = mesh.tri, i, c, seen, out;
    if (array_length(list) != n) return undefined;
    seen = array_create(n, false);
    out = array_create(n, 0);
    for (i = 0; i < n; i++) {
        c = list[i];
        if (!is_numeric(c)) return undefined;
        c = real(c);
        if (c < 0 || c >= n || c != floor(c)) return undefined;
        if (seen[c]) return undefined;
        seen[c] = true;
        out[i] = c;
    }
    return out;
}

// ---- pictures -----------------------------------------------------------------------------------

/// Starts every picture of the package.
function __cutout_pictures(pack, b, list) {
    var i, im, e, n, w, h, good, g = __cutout_global(), k, at;
    // Shrunk copies for masks with padding: of the source's own picture and of all its variants.
    for (i = 0; i < pack.part_count; i++) {
        k = pack.mask[i];
        if (k < 0 || pack.pad[i] * 100 < 1) continue;
        __cutout_image_inset(pack, pack.img[k], pack.pad[i]);
        for (n = 0; n < array_length(pack.vpart); n++) if (pack.vpart[n] == k) __cutout_image_inset(pack, pack.vimg[n], pack.pad[i]);
    }
    n = array_length(pack.images);
    for (i = 0; i < n; i++) {
        im = pack.images[i];
        if (im.from >= 0) {
            im.w = pack.images[im.from].w;
            im.h = pack.images[im.from].h;
            continue;
        }
        e = __cutout_zip_open(b, list, im.name);
        if (e == undefined) __cutout_fail("the picture '" + im.name + "' is missing");
        at = e[1];
        good = e[2] > 33;
        if (good) good = buffer_peek(e[0], at, buffer_u8) == 137 && buffer_peek(e[0], at + 1, buffer_u8) == 80 && buffer_peek(e[0], at + 12, buffer_u8) == 73;
        if (good) {
            w = buffer_peek(e[0], at + 18, buffer_u8) * 256 + buffer_peek(e[0], at + 19, buffer_u8);
            h = buffer_peek(e[0], at + 22, buffer_u8) * 256 + buffer_peek(e[0], at + 23, buffer_u8);
            good = w > 0 && h > 0 && w <= 8192 && h <= 8192 && buffer_peek(e[0], at + 17, buffer_u8) == 0 && buffer_peek(e[0], at + 21, buffer_u8) == 0;
        }
        if (good) {
            im.w = w;
            im.h = h;
            if (__cutout_web()) im.sprite = sprite_add("data:image/png;base64," + buffer_base64_encode(e[0], at, e[2]), 1, false, false, 0, 0);
            else {
                var file = "cutout_" + string(g.files) + ".tmp.png";
                g.files++;
                buffer_save_ext(e[0], file, at, e[2]);
                im.sprite = sprite_add(file, 1, false, false, 0, 0);
                file_delete(file);
            }
            good = sprite_exists(im.sprite);
        }
        if (e[3]) buffer_delete(e[0]);
        if (!good) __cutout_fail("the picture '" + im.name + "' can't be read: it has to be a PNG of at most 8192 pixels");
    }
}

function __cutout_image_inset(pack, image, pad) {
    if (image < 0) return;
    pack.images[__cutout_image(pack, pack.images[image].name, pad)].from = image;
}

/// Whether the pictures of a package have arrived. Outside browsers that is so as soon as `cutout_load` returns.
/// Drawing a package that is not ready draws nothing.
function cutout_is_ready(pack) {
    if (pack.state != 0) return pack.state > 0;
    var i, n = array_length(pack.images), im;
    for (i = 0; i < n; i++) {
        im = pack.images[i];
        if (im.from >= 0) continue;
        if (sprite_exists(im.sprite) && sprite_get_width(im.sprite) == im.w && sprite_get_height(im.sprite) == im.h) continue;
        if (pack.wait == 0) pack.wait = current_time + 30000;
        if (!__cutout_web() || current_time > pack.wait) {
            pack.state = -1;
            __cutout_error("the picture '" + im.name + "' can't be shown");
        }
        return false;
    }
    if (__cutout_web() && pack.wait != -1) {
        // One step more: the runner gives a picture its size a moment before it can be drawn.
        pack.wait = -1;
        return false;
    }
    pack.state = __cutout_pages(pack) ? 1 : -1;
    return pack.state > 0;
}

/// Finds a place for every picture on as few pages as possible, in rows of similar height. Returns the sizes of the pages.
function __cutout_pack(pack) {
    var n = array_length(pack.images), i, im, keys = array_create(n), side = 64, w, h, cx, cy, row, page, big = 2048, sizes = [], tall = 0;
    if (n == 0) return sizes;
    for (i = 0; i < n; i++) {
        im = pack.images[i];
        w = im.w + im.gutter * 2;
        h = im.h + im.gutter * 2;
        while (max(w, h) > big) big *= 2;
        while (max(w, h) > side) side *= 2;
        keys[i] = h * 100000 + i;
    }
    array_sort(keys, false);
    // the smallest square that holds them all, up to the biggest page
    while (true) {
        cx = 0;
        cy = 0;
        row = 0;
        page = 0;
        sizes = [];
        for (i = 0; i < n; i++) {
            im = pack.images[keys[i] mod 100000];
            w = im.w + im.gutter * 2;
            h = im.h + im.gutter * 2;
            if (cx + w > side) {
                cx = 0;
                cy += row;
                row = 0;
            }
            if (cy + h > side) {
                if (side < big) break;
                array_push(sizes, [side, side]);
                page++;
                cx = 0;
                cy = 0;
                row = 0;
            }
            im.page = page;
            im.at_x = cx + im.gutter;
            im.at_y = cy + im.gutter;
            cx += w;
            row = max(row, h);
            tall = cy + row;
        }
        if (i == n) break;
        side *= 2;
    }
    h = side;
    while (h / 2 >= tall && h > 64) h /= 2;
    array_push(sizes, [side, h]);
    return sizes;
}

/// Draws the pictures on the pages. Colours are multiplied by alpha there, so edges stay clean when the character is scaled.
function __cutout_pages(pack) {
    var sizes = __cutout_pack(pack), p, i, im, s, t, n = array_length(pack.images), world = matrix_get(matrix_world), shader = shader_current(), w, h, k, done = true, sx, sy;
    gpu_push_state();
    gpu_set_blendenable(false);
    gpu_set_alphatestenable(false);
    gpu_set_colorwriteenable(true, true, true, true);
    gpu_set_cullmode(cull_noculling);
    gpu_set_ztestenable(false);
    gpu_set_zwriteenable(false);
    gpu_set_fog(false, c_black, 0, 1);
    gpu_set_tex_filter(false);
    matrix_set(matrix_world, matrix_build_identity());
    for (p = 0; p < array_length(sizes) && done; p++) {
        w = sizes[p][0];
        h = sizes[p][1];
        s = surface_create(w, h);
        if (!surface_exists(s)) {
            done = __cutout_error("there is not enough graphics memory");
            break;
        }
        surface_set_target(s);
        draw_clear_alpha(c_black, 0);
        shader_set(shd_cutoutplayer_page);
        for (i = 0; i < n; i++) {
            im = pack.images[i];
            if (im.page != p || im.from >= 0) continue;
            // the picture, and its edge once more around it
            for (k = 0; k < 9; k++) {
                sx = k mod 3;
                sy = k div 3;
                draw_sprite_part_ext(im.sprite, 0, sx == 2 ? im.w - 1 : 0, sy == 2 ? im.h - 1 : 0, sx == 1 ? im.w : 1, sy == 1 ? im.h : 1,
                    im.at_x + (sx == 0 ? -1 : (sx == 1 ? 0 : im.w)), im.at_y + (sy == 0 ? -1 : (sy == 1 ? 0 : im.h)), 1, 1, c_white, 1);
            }
        }
        shader_reset();
        surface_reset_target();
        for (i = 0; i < n; i++) {
            im = pack.images[i];
            if (im.page != p || im.from < 0) continue;
            t = __cutout_inset(pack.images[im.from], im.inset);
            surface_set_target(s);
            shader_set(shd_cutoutplayer_page);
            draw_surface_part(t, 0, 0, im.w, im.h, im.at_x, im.at_y);
            shader_reset();
            surface_reset_target();
            surface_free(t);
        }
        t = sprite_create_from_surface(s, 0, 0, w, h, false, false, 0, 0);
        surface_free(s);
        if (!sprite_exists(t)) {
            done = __cutout_error("there is not enough graphics memory");
            break;
        }
        array_push(pack.pages, t);
        array_push(pack.page_tex, sprite_get_texture(t, 0));
        var q = sprite_get_uvs(t, 0), du = (q[2] - q[0]) / w, dv = (q[3] - q[1]) / h;
        for (i = 0; i < n; i++) {
            im = pack.images[i];
            if (im.page != p) continue;
            im.u0 = q[0] + im.at_x * du;
            im.v0 = q[1] + im.at_y * dv;
            im.u1 = q[0] + (im.at_x + im.w) * du;
            im.v1 = q[1] + (im.at_y + im.h) * dv;
        }
    }
    matrix_set(matrix_world, world);
    gpu_pop_state();
    if (shader != -1) shader_set(shader);
    __cutout_drop_sprites(pack);
    return done;
}

function __cutout_drop_sprites(pack) {
    for (var i = 0; i < array_length(pack.images); i++) {
        var s = pack.images[i].sprite;
        if (s != -1) if (sprite_exists(s)) sprite_delete(s);
        pack.images[i].sprite = -1;
    }
}

/// A surface with a picture's alpha, made smaller by `pad` pixels all round: the lowest alpha within that distance.
function __cutout_inset(im, pad) {
    static u_at = shader_get_uniform(shd_cutoutplayer_inset, "u_at");
    static u_size = shader_get_uniform(shd_cutoutplayer_inset, "u_size");
    static u_rect = shader_get_uniform(shd_cutoutplayer_inset, "u_rect");
    static u_image = shader_get_sampler_index(shd_cutoutplayer_inset, "u_image");
    var w = 1, h = 1, at = [], i, j, r = ceil(pad), a, b, t, q = sprite_get_uvs(im.sprite, 0), part, n;
    while (w < im.w) w *= 2;
    while (h < im.h) h *= 2;
    for (j = -r; j <= r; j++) for (i = -r; i <= r; i++) if (i * i + j * j <= pad * pad) array_push(at, i, j);
    for (i = 0; i < 24; i++) array_push(at, pad * cos(i * pi / 12), pad * sin(i * pi / 12));
    a = surface_create(w, h);
    b = surface_create(w, h);
    surface_set_target(a);
    draw_clear_alpha(c_white, 1);
    surface_reset_target();
    n = array_length(at);
    for (i = 0; i < n; i += 64) {
        part = array_create(64, 0);
        for (j = 0; j < 64 && i + j < n; j++) part[j] = at[i + j];
        surface_set_target(b);
        draw_clear_alpha(c_black, 0);
        shader_set(shd_cutoutplayer_inset);
        texture_set_stage(u_image, sprite_get_texture(im.sprite, 0));
        gpu_set_tex_filter_ext(u_image, true);
        gpu_set_tex_repeat_ext(u_image, false);
        shader_set_uniform_f_array(u_at, part);
        shader_set_uniform_f(u_size, w, h, im.w, im.h);
        shader_set_uniform_f(u_rect, q[0], q[1], q[2] - q[0], q[3] - q[1]);
        draw_surface(a, 0, 0);
        shader_reset();
        surface_reset_target();
        t = a;
        a = b;
        b = t;
    }
    surface_free(b);
    return a;
}

/// Frees a package with its pictures. Characters made from it are not drawn any more.
function cutout_free(pack) {
    var g = __cutout_global(), i = array_get_index(g.packs, pack);
    if (i >= 0) array_delete(g.packs, i, 1);
    __cutout_drop(pack);
}

function __cutout_drop(pack) {
    if (pack.freed) return;
    pack.freed = true;
    pack.state = -1;
    __cutout_forget(pack, -1);
    __cutout_drop_sprites(pack);
    for (var i = 0; i < array_length(pack.pages); i++) if (sprite_exists(pack.pages[i])) sprite_delete(pack.pages[i]);
    pack.pages = [];
    pack.page_tex = [];
}

/// What was damaged or left out of a package, as a list of sentences. Look at it once for each new file.
function cutout_get_warnings(pack) {
    return pack.warnings;
}

/// The names in a package. `what` is "animations", "skins", "parts", "variants" (of one part, or of all), "states" or "events".
function cutout_get_names(pack, what, part = "") {
    var out = [], i, k, j, e, from = undefined;
    switch (what) {
        case "animations": from = pack.anims.names; break;
        case "skins": from = pack.skins.names; break;
        case "parts": from = pack.parts.names; break;
        case "states": from = pack.states.names; break;
        case "variants":
            k = part == "" ? -1 : __cutout_find(pack.parts, part);
            for (i = 0; i < array_length(pack.vpart); i++) if (part == "" || (k >= 0 && pack.vpart[i] == k)) array_push(out, pack.variants.names[i]);
            return out;
        case "events":
            for (i = 0; i < array_length(pack.anim); i++) for (k = 0; k < pack.anim[i].n; k++) {
                e = pack.anim[i].frames[k].ev;
                if (e != undefined) for (j = 0; j < array_length(e); j++) if (!array_contains(out, e[j][0])) array_push(out, e[j][0]);
            }
            return out;
    }
    if (from != undefined) array_copy(out, 0, from, 0, array_length(from));
    return out;
}

/// The point of the canvas, in pixels from its top left corner, that sits at a character's x and y. It starts in the middle.
/// Set it to the feet to place characters on the floor.
function cutout_set_origin(pack, xx, yy) {
    pack.ox = xx;
    pack.oy = yy;
}

/// Smooth drawing (true, as a package starts) or hard pixels (false), for pixel art.
function cutout_set_filter(pack, smooth) {
    pack.filter = smooth;
}
