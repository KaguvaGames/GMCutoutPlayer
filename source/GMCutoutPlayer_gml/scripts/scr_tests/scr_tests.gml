// The self-test of GMCutoutPlayer. It runs with CUTOUTPLAYER_RUN=autotest, the argument -autotest, or ?autotest=1 in a browser.
// The log (cutoutplayer_log.txt) and pictures are left in the save folder; in a browser they are sent to the test server.

function test_web() {
    return os_browser != browser_not_a_browser;
}

function test_log(line) {
    array_push(global.test.lines, line);
    show_debug_message("[cutoutplayer] " + line);
    if (test_web()) return;
    var f = file_text_open_append("cutoutplayer_log.txt");   // at once: a crash must not take the log with it
    file_text_write_string(f, line);
    file_text_writeln(f);
    file_text_close(f);
}

function test_ok(good, what) {
    if (good) {
        global.test.pass++;
        return true;
    }
    global.test.fail++;
    if (global.test.fail <= 60) test_log("FAIL " + what);
    return false;
}

function test_near(a, b, what, room_for = 0.001) {
    return test_ok(is_numeric(a) && is_numeric(b) && abs(a - b) <= room_for, what + ": " + string(a) + ", expected " + string(b));
}

function test_same(a, b, what) {
    return test_ok(a == b, what + ": " + string(a) + ", expected " + string(b));
}

function test_save_text(file, text) {
    if (test_web()) {
        http_request("/save?name=" + file, "POST", ds_map_create(), text);
        return;
    }
    var b = buffer_create(string_byte_length(text) + 1, buffer_grow, 1);
    buffer_write(b, buffer_text, text);
    buffer_save(b, file);
    buffer_delete(b);
}

function test_save_surface(s, name) {
    if (!test_web()) {
        surface_save(s, "cutoutplayer_" + name + ".png");
        return;
    }
    var w = surface_get_width(s), h = surface_get_height(s), b = buffer_create(w * h * 4, buffer_fixed, 1);
    buffer_get_surface(b, s, 0);
    test_save_text("cutoutplayer_" + name + "_" + string(w) + "x" + string(h) + ".rgba.b64", buffer_base64_encode(b, 0, w * h * 4));
    buffer_delete(b);
}

function test_read_json(file) {
    var b = buffer_load(file), v;
    if (b < 0) return undefined;
    v = json_parse(__cutout_text(b, 0, buffer_get_size(b)));
    buffer_delete(b);
    return v;
}

// ---- the queue ------------------------------------------------------------------------------------

function test_begin() {
    global.test = { lines: [], pass: 0, fail: 0, jobs: [], done: false, quit_in: 30, wait: 0, packs: [], named: {}, notes: [], left: 0 };
    if (!test_web() && file_exists("cutoutplayer_log.txt")) file_delete("cutoutplayer_log.txt");
    test_log("GMCutoutPlayer " + CUTOUT_VERSION + ", GameMaker " + GM_runtime_version + (test_web() ? ", browser" : ", os " + string(os_type)) + (code_is_compiled() ? ", compiled" : ""));
    var add = function(name, f, arg = undefined) { array_push(global.test.jobs, { name: name, f: f, arg: arg }); };
    test_load("ticko", "ticko.spla");
    test_load("tricky", "tricky.spla");
    test_load("packed", "tricky_packed.spla");
    add("ticko: corners", test_golden, ["ticko", "ticko.golden.json"]);
    add("tricky: corners", test_golden, ["tricky", "tricky.golden.json"]);
    add("packed again: corners", test_golden, ["packed", "tricky.golden.json"]);
    add("ticko: pictures", test_pictures, ["ticko", "ticko.pictures.json"]);
    add("tricky: pictures", test_pictures, ["tricky", "tricky.pictures.json"]);
    if (file_exists("ref/list.json")) {
        var list = test_read_json("ref/list.json");
        for (var i = 0; i < array_length(list); i++) {
            test_load(list[i], "ref/" + list[i] + ".spla");
            add("file " + list[i] + ": corners", test_golden, [list[i], "ref/" + list[i] + ".golden.json"]);
            add("file " + list[i] + ": pictures", test_pictures, [list[i], "ref/" + list[i] + ".pictures.json"]);
        }
    }
    else test_log("(files of the editor's author are not in this build)");
    add("damaged files", test_broken);
    add("random damage", test_random_damage);
    add("manifests", test_manifests);
    add("playing", test_playing);
    add("events", test_events);
    add("going over", test_mixing);
    add("smooth", test_smooth);
    add("looks", test_looks);
    add("parts", test_parts);
    add("drawing", test_drawing);
    add("masks", test_masks);
    add("memory", test_memory);
}

function test_load(name, file) {
    var t = get_timer(), pack = cutout_load(file);
    if (!test_ok(pack != undefined, file + " loads: " + cutout_get_error())) return;
    test_log("     " + file + ": " + string(pack.part_count) + " parts, " + string(array_length(pack.anim)) + " animations, " + string((get_timer() - t) / 1000) + " ms");
    global.test.named[$ name] = pack;
    array_push(global.test.packs, pack);
}

/// One test in each Draw event.
function test_draw() {
    var t = global.test, i;
    for (i = 0; i < array_length(t.packs); i++) if (!cutout_is_ready(t.packs[i]) && t.wait < 1200) {   // a browser is still loading the pictures
        t.wait++;
        return;
    }
    if (t.done) {
        t.quit_in--;
        if (t.quit_in == 0 && !test_web()) game_end();
        return;
    }
    if (array_length(t.jobs)) {
        var j = array_shift(t.jobs), fails = t.fail, t0 = get_timer();
        try {
            j.f(j.arg);
        }
        catch (e) {
            test_ok(false, j.name + " stopped: " + (is_struct(e) ? string(e.message) + " " + string(e[$ "stacktrace"]) : string(e)));
        }
        test_log((t.fail == fails ? "ok   " : "BAD  ") + j.name + " (" + string((get_timer() - t0) / 1000) + " ms)");
        return;
    }
    t.done = true;
    test_log("passed " + string(t.pass) + ", failed " + string(t.fail));
    test_log("RESULT=" + (t.fail == 0 && t.pass > 0 ? "PASS" : "FAIL"));
    show_debug_message("[cutoutplayer] autotest done pass=" + string(t.pass) + " fail=" + string(t.fail));
    if (test_web()) test_save_text("cutoutplayer_log.txt", string_join_ext("\n", t.lines) + "\n");
}

// ---- against tools/reference/reference.py ---------------------------------------------------------

/// Builds frames as the player does and compares every corner with the reference.
function test_golden(arg) {
    var pack = global.test.named[$ arg[0]], gold = test_read_json(arg[1]), i, k, p, f, rows, look, out = { vb: [], seg: [], n: 0 }, b, at, stride, seg, q, worst = 0, worst_alpha = 0, count = 0, bad = 0, where = "";
    if (!test_ok(pack != undefined && is_struct(gold), arg[1] + " can be read")) return;
    stride = pack.masks ? 36 : 20;
    for (i = 0; i < array_length(gold.frames); i++) {
        f = gold.frames[i];
        look = __cutout_look(pack, f[0], array_create(pack.part_count, -2), array_create(pack.part_count, false));
        __cutout_build(pack, look, pack.anim[f[1]].frames[f[2]], out);
        // all corners without a mask, in the order they are drawn
        var got = [], alphas = [];
        for (q = 0; q < array_length(out.seg); q++) {
            seg = out.seg[q];
            b = buffer_create_from_vertex_buffer(seg[0], buffer_fixed, 1);
            for (k = 0; k < seg[3]; k++) {
                at = k * stride;
                if (pack.masks) if (buffer_peek(b, at + 28, buffer_f32) > 0.5) continue;
                if (buffer_peek(b, at + 11, buffer_u8) == 0) continue;
                array_push(got, buffer_peek(b, at, buffer_f32), buffer_peek(b, at + 4, buffer_f32));
                array_push(alphas, buffer_peek(b, at + 11, buffer_u8) / 255);
            }
            buffer_delete(b);
        }
        rows = f[3];
        p = 0;
        for (k = 0; k < array_length(rows); k++) {
            if (rows[k][1] || rows[k][2] * 255 < 1) continue;
            var want = rows[k][3], n = array_length(want);
            for (q = 0; q < n; q++) {
                if (p + q >= array_length(got)) {
                    bad++;
                    break;
                }
                var gap = abs(got[p + q] - want[q]);
                if (gap > worst) {
                    worst = gap;
                    where = "skin " + string(f[0]) + ", animation " + string(f[1]) + ", frame " + string(f[2]) + ", part " + pack.parts.names[rows[k][0]];
                }
            }
            if (p div 2 < array_length(alphas)) worst_alpha = max(worst_alpha, abs(alphas[p div 2] - rows[k][2]));
            p += n;
            count += n div 2;
        }
        if (p != array_length(got)) bad++;
    }
    for (i = 0; i < array_length(out.vb); i++) vertex_delete_buffer(out.vb[i]);
    test_log("     " + string(array_length(gold.frames)) + " frames, " + string(count) + " corners, worst " + string_format(worst, 1, 5) + " pixels, alpha " + string_format(worst_alpha, 1, 5));
    test_ok(bad == 0, arg[1] + ": the same number of corners");
    test_ok(worst < 0.01, arg[1] + ": corners are up to " + string(worst) + " pixels away (" + where + ")");
    test_ok(worst_alpha < 0.005, arg[1] + ": alpha is up to " + string(worst_alpha) + " away");
    test_ok(count > 0, arg[1] + ": something was compared");
}

function test_stage(pack) {
    return surface_create(pack.width, pack.height);
}

/// Draws a character on a surface the size of the canvas, one to one.
function test_shot(ch, s) {
    surface_set_target(s);
    draw_clear(make_colour_rgb(96, 128, 168));
    cutout_draw(ch);
    surface_reset_target();
}

function test_pictures(arg) {
    var pack = global.test.named[$ arg[0]], gold = test_read_json(arg[1]), i, k, x0, y0, c, s, ch, want, b, w, h, total, worst, sum, at, gap;
    if (!test_ok(pack != undefined && is_array(gold), arg[1] + " can be read")) return;
    w = pack.width;
    h = pack.height;
    s = test_stage(pack);
    b = buffer_create(w * h * 4, buffer_fixed, 1);
    for (i = 0; i < array_length(gold); i++) {
        ch = cutout_create(pack, pack.ox, pack.oy);
        var g = gold[i];
        ch.skin = g.skin;
        cutout_play(ch, pack.anims.names[g.animation]);
        cutout_set_frame(ch, g.frame);
        test_shot(ch, s);
        if (i < 3) test_save_surface(s, string_replace_all(arg[0], " ", "_") + "_" + string(g.skin) + "_" + string(g.animation) + "_" + string(g.frame));
        buffer_get_surface(b, s, 0);
        want = buffer_base64_decode(g.rgb);
        worst = 0;
        total = 0;
        var bw = w div 64, bh = h div 64;
        for (k = 0; k < 4096; k++) for (c = 0; c < 3; c++) {
            sum = 0;
            x0 = (k mod 64) * bw;
            y0 = (k div 64) * bh;
            // every second pixel of big blocks is enough and keeps the test short in browsers
            for (at = 0; at < bw * bh; at++) sum += buffer_peek(b, ((y0 + at div bw) * w + x0 + at mod bw) * 4 + c, buffer_u8);
            gap = abs(sum / (bw * bh) - buffer_peek(want, k * 3 + c, buffer_u8));
            worst = max(worst, gap);
            total += gap;
        }
        buffer_delete(want);
        test_log("     picture " + string(i) + ": " + string_format(total / 12288, 1, 3) + " of 255 away on average, at most " + string_format(worst, 1, 1));
        test_ok(total / 12288 < 0.6, arg[1] + " picture " + string(i) + " is " + string(total / 12288) + " away on average");
        test_ok(worst < 30, arg[1] + " picture " + string(i) + " is " + string(worst) + " away at one place");
        cutout_destroy(ch);
    }
    buffer_delete(b);
    surface_free(s);
}

// ---- files that are not as they should be ---------------------------------------------------------

/// A stored zip made of [name, buffer or text] pairs.
function test_zip(files) {
    var b = buffer_create(1024, buffer_grow, 1), i, n = array_length(files), dir = [], size, crc, at, from, nm, t;
    for (i = 0; i < n; i++) {
        nm = files[i][0];
        t = files[i][1];
        if (is_string(t)) {
            size = string_byte_length(t);
            from = buffer_create(size + 1, buffer_fixed, 1);
            buffer_write(from, buffer_text, t);
        }
        else {
            from = t;
            size = buffer_get_size(t);
        }
        crc = size > 0 ? 4294967295 - real(buffer_crc32(from, 0, size)) : 0;
        at = buffer_tell(b);
        buffer_write(b, buffer_u32, 67324752);
        buffer_write(b, buffer_u16, 20); buffer_write(b, buffer_u16, 2048); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u32, 0);
        buffer_write(b, buffer_u32, crc); buffer_write(b, buffer_u32, size); buffer_write(b, buffer_u32, size);
        buffer_write(b, buffer_u16, string_byte_length(nm)); buffer_write(b, buffer_u16, 0);
        buffer_write(b, buffer_text, nm);
        for (var k = 0; k < size; k++) buffer_write(b, buffer_u8, buffer_peek(from, k, buffer_u8));
        if (is_string(t)) buffer_delete(from);
        array_push(dir, [nm, crc, size, at]);
    }
    at = buffer_tell(b);
    for (i = 0; i < n; i++) {
        buffer_write(b, buffer_u32, 33639248);
        buffer_write(b, buffer_u16, 20); buffer_write(b, buffer_u16, 20); buffer_write(b, buffer_u16, 2048); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u32, 0);
        buffer_write(b, buffer_u32, dir[i][1]); buffer_write(b, buffer_u32, dir[i][2]); buffer_write(b, buffer_u32, dir[i][2]);
        buffer_write(b, buffer_u16, string_byte_length(dir[i][0])); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u32, 0);
        buffer_write(b, buffer_u32, dir[i][3]);
        buffer_write(b, buffer_text, dir[i][0]);
    }
    size = buffer_tell(b) - at;
    buffer_write(b, buffer_u32, 101010256);
    buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u16, 0); buffer_write(b, buffer_u16, n); buffer_write(b, buffer_u16, n); buffer_write(b, buffer_u32, size); buffer_write(b, buffer_u32, at); buffer_write(b, buffer_u16, 0);
    size = buffer_tell(b);
    t = buffer_create(size, buffer_fixed, 1);
    buffer_copy(b, 0, size, t, 0);
    buffer_delete(b);
    return t;
}

/// Loads a buffer that must be refused with a reason.
function test_refused(b, words, what) {
    var pack = cutout_load_buffer(b), text = cutout_get_error();
    test_ok(pack == undefined, what + " is refused");
    if (pack != undefined) cutout_free(pack);
    test_ok(string_pos(words, text) > 0, what + " says why: '" + text + "', expected '" + words + "'");
}

function test_broken() {
    var b = buffer_load("tricky.spla"), size = buffer_get_size(b), i, t, k, pack, packed = buffer_load("tricky_packed.spla"), end_at;
    test_ok(cutout_load("nothing.spla") == undefined && string_pos("no file", cutout_get_error()) > 0, "a missing file is told: " + cutout_get_error());
    test_ok(cutout_load(undefined) == undefined, "undefined is no file");
    test_ok(cutout_load_buffer(-1) == undefined, "a missing buffer is told");
    test_ok(cutout_load_buffer(b, size + 5) == undefined, "a place after the end is told");
    test_ok(cutout_load_buffer(b, 0, size + 1) == undefined, "a size over the end is told");
    // cut off at many places
    for (i = 1; i < 40; i++) {
        t = buffer_create(max(1, floor(size * i / 40)), buffer_fixed, 1);
        buffer_copy(b, 0, buffer_get_size(t), t, 0);
        pack = cutout_load_buffer(t);
        test_ok(pack == undefined && cutout_get_error() != "", "a file cut off at " + string(i) + "/40 is refused");
        buffer_delete(t);
    }
    // in the middle of a bigger buffer
    t = buffer_create(size + 300, buffer_fixed, 1);
    buffer_fill(t, 0, buffer_u8, 80, size + 300);
    buffer_copy(b, 0, size, t, 123);
    pack = cutout_load_buffer(t, 123, size);
    test_ok(pack != undefined, "a package inside a bigger buffer loads: " + cutout_get_error());
    if (pack != undefined) cutout_free(pack);
    buffer_delete(t);
    t = test_zip([["readme.txt", "hello"]]);
    test_refused(t, "manifest.json is missing", "a zip without a manifest");
    buffer_delete(t);
    t = test_zip([["manifest.json", ""]]);
    test_refused(t, "damaged", "an empty manifest");
    buffer_delete(t);
    t = test_zip([["manifest.json", "{\"format\":\"spla\",\"version\":1,"]]);
    test_refused(t, "damaged", "a manifest that stops");
    // flags and methods of the first entry of the list
    end_at = buffer_peek(t, buffer_get_size(t) - 6, buffer_u32);
    buffer_poke(t, end_at + 8, buffer_u16, 2049);
    test_refused(t, "password", "a package with a password");
    buffer_poke(t, end_at + 8, buffer_u16, 2048);
    buffer_poke(t, end_at + 10, buffer_u16, 12);
    test_refused(t, "not supported", "another way of packing");
    buffer_poke(t, end_at + 10, buffer_u16, 0);
    buffer_poke(t, 50, buffer_u8, 33);
    test_refused(t, "checksum", "a changed manifest");
    buffer_poke(t, end_at + 24, buffer_u32, 4000000000);
    test_refused(t, "too big", "a size of 4 GB");
    buffer_poke(t, buffer_get_size(t) - 12, buffer_u16, 65535);
    test_refused(t, "zip64", "a zip64 file");
    buffer_delete(t);
    // packed data that goes wrong in every way: the size in the list stays, the bytes change
    random_set_seed(5);
    k = buffer_create(buffer_get_size(packed), buffer_fixed, 1);
    buffer_copy(packed, 0, buffer_get_size(packed), k, 0);
    var told = 0;
    for (i = 0; i < 60; i++) {
        var at = 43 + irandom(3000), old = buffer_peek(k, at, buffer_u8);
        buffer_poke(k, at, buffer_u8, (old + 1 + irandom(253)) mod 256);
        pack = cutout_load_buffer(k);
        if (pack == undefined) told++;
        else cutout_free(pack);
        buffer_poke(k, at, buffer_u8, old);
    }
    test_same(told, 60, "changed packed data is always noticed");
    buffer_delete(k);
    buffer_delete(b);
    buffer_delete(packed);
}

/// Bytes changed at random anywhere: the player may take the file or refuse it, but must not stop the game.
function test_random_damage() {
    var b = buffer_load("tricky.spla"), size = buffer_get_size(b), i, k, n = test_web() ? 60 : 250, t = buffer_create(size, buffer_fixed, 1), pack, refused = 0, taken = 0, dir = buffer_peek(b, size - 6, buffer_u32), at, ch, stopped = 0;
    random_set_seed(11);
    for (i = 0; i < n; i++) {
        buffer_copy(b, 0, size, t, 0);
        repeat (1 + irandom(4)) {
            // half of them in the lists of the zip, where places and sizes are
            at = i mod 2 == 0 ? dir + irandom(size - dir - 1) : irandom(size - 1);
            buffer_poke(t, at, buffer_u8, irandom(255));
        }
        try {
            pack = cutout_load_buffer(t);
            if (pack == undefined) {
                refused++;
                test_ok(cutout_get_error() != "", "a refused file has a reason");
            }
            else {
                taken++;
                ch = cutout_create(pack, 0, 0, pack.anims.names[0]);
                cutout_update(ch, 0.3);
                cutout_get_bounds(ch);
                cutout_destroy(ch);
                cutout_free(pack);
            }
        }
        catch (e) {
            stopped++;
            test_ok(false, "damage " + string(i) + " stops the game: " + (is_struct(e) ? string(e[$ "message"]) : string(e)));
        }
    }
    test_log("     " + string(n) + " damaged files: " + string(refused) + " refused, " + string(taken) + " taken");
    test_same(stopped, 0, "damaged files never stop the game");
    test_ok(refused > n / 3, "most of them are noticed");
    buffer_delete(b);
    buffer_delete(t);
}

/// A package with this text as its manifest and a small picture "a.png".
function test_manifest(text) {
    var png = buffer_base64_decode("iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAFUlEQVR4nGM8EaXxnwEJMCFziBMAAJbIAlHaOQ0tAAAAAElFTkSuQmCC"), b = test_zip([["manifest.json", text], ["a.png", png]]), pack = cutout_load_buffer(b);
    buffer_delete(png);
    buffer_delete(b);
    return pack;
}

function test_manifest_refused(text, words) {
    var pack = test_manifest(text);
    test_ok(pack == undefined, "refused: " + text);
    if (pack != undefined) cutout_free(pack);
    test_ok(string_pos(words, cutout_get_error()) > 0, "'" + cutout_get_error() + "' names '" + words + "'");
}

function test_manifests() {
    var head = "{\"format\":\"spla\",\"version\":1,\"canvas\":{\"width\":8,\"height\":8}", part = "\"parts\":[{\"id\":\"p\",\"asset\":\"a.png\",\"width\":4,\"height\":4}]", pack, i, ch;
    test_manifest_refused("[]", "damaged");
    test_manifest_refused("7", "damaged");
    test_manifest_refused("{}", "does not belong");
    test_manifest_refused("{\"format\":\"zip\",\"version\":1}", "does not belong");
    test_manifest_refused("{\"format\":\"spla\",\"canvas\":{\"width\":8,\"height\":8}}", "version");
    test_manifest_refused("{\"format\":\"spla\",\"version\":2,\"canvas\":{\"width\":8,\"height\":8}}", "version 2");
    test_manifest_refused("{\"format\":\"spla\",\"version\":\"1\",\"canvas\":{\"width\":8,\"height\":8}}", "version");
    test_manifest_refused("{\"format\":\"spla\",\"version\":1}", "canvas");
    test_manifest_refused("{\"format\":\"spla\",\"version\":1,\"canvas\":{\"width\":0,\"height\":8}}", "canvas");
    test_manifest_refused(head + ",\"parts\":[5]}", "part 0");
    test_manifest_refused(head + ",\"parts\":[{\"width\":4}]}", "no name");
    test_manifest_refused(head + ",\"parts\":[{\"id\":\"p\",\"asset\":\"b.png\"}]}", "missing");
    test_manifest_refused(head + ",\"parts\":[{\"id\":\"p\",\"asset\":\"manifest.json\"}]}", "PNG");
    test_manifest_refused(head + ",\"animations\":[{\"id\":\"x\",\"frames\":[3]}]}", "frame 0");
    // odd, but usable
    pack = test_manifest(head + "}");
    test_ok(pack != undefined, "a package with nothing in it loads: " + cutout_get_error());
    if (pack != undefined) {
        ch = cutout_create(pack, 0, 0);
        test_ok(!cutout_play(ch, "walk"), "it has no animations");
        cutout_update(ch, 1);
        cutout_draw(ch);
        test_same(cutout_get_bounds(ch), undefined, "nothing has no bounds");
        cutout_destroy(ch);
        cutout_free(pack);
    }
    var odd = [
        ",\"parts\":5,\"animations\":{},\"skins\":\"no\"}",
        "," + part + ",\"animations\":[{\"id\":\"a\",\"fps\":0,\"frames\":[]}]}",
        "," + part + ",\"animations\":[{\"id\":\"a\",\"fps\":\"fast\",\"frames\":[{\"parts\":[{\"part\":\"gone\"},{\"part\":7},{},9,{\"part\":\"p\",\"x\":\"left\",\"rotation\":null,\"opacity\":5,\"tint\":[1,2],\"state\":\"no\",\"nextState\":3,\"stateMix\":9}],\"events\":[4,{\"data\":{}}]}]}]}",
        ",\"parts\":[{\"id\":\"p\",\"asset\":\"a.png\",\"width\":4,\"height\":4,\"mask\":{\"source\":\"gone\"}},{\"id\":\"q\",\"asset\":\"a.png\",\"width\":4,\"height\":4,\"mask\":{\"source\":\"q\",\"padding\":99}}],\"animations\":[{\"id\":\"a\",\"frames\":[{\"parts\":[{\"part\":\"p\",\"x\":1,\"y\":1},{\"part\":\"q\",\"x\":1,\"y\":1}]}]}]}",
        ",\"parts\":[{\"id\":\"p\",\"asset\":\"a.png\",\"width\":4,\"height\":4,\"mesh\":{\"vertices\":[{\"x\":0,\"y\":0},{\"x\":4,\"y\":0},{\"x\":4,\"y\":4}],\"indices\":[0,1,9]}}],\"animations\":[{\"id\":\"a\",\"frames\":[{\"parts\":[{\"part\":\"p\",\"vertices\":[1,2]}]}]}]}",
        ",\"parts\":[{\"id\":\"p\",\"asset\":\"a.png\",\"width\":4,\"height\":4,\"mesh\":{\"vertices\":[{\"x\":0,\"y\":0},{\"x\":4,\"y\":0},{\"x\":4,\"y\":4}],\"indices\":[0,1,2]}}],\"animations\":[{\"id\":\"a\",\"frames\":[{\"parts\":[{\"part\":\"p\",\"vertices\":[{\"x\":1}],\"triangleOrder\":[4]}]}]}]}",
        "," + part + ",\"variants\":[{\"id\":\"v\",\"part\":\"gone\",\"asset\":\"a.png\"}],\"skins\":[{\"id\":\"s\",\"parts\":{\"gone\":{\"variant\":\"v\"},\"p\":{\"variant\":\"nope\",\"states\":{\"z\":\"v\"}}}}],\"states\":[{\"id\":\"t\",\"part\":\"gone\"}],\"animations\":[{\"id\":\"a\",\"frames\":[{\"parts\":[{\"part\":\"p\"}]}]}]}"];
    for (i = 0; i < array_length(odd); i++) {
        pack = test_manifest(head + odd[i]);
        if (!test_ok(pack != undefined, "odd manifest " + string(i) + " loads: " + cutout_get_error())) continue;
        if (i > 0) test_ok(array_length(cutout_get_warnings(pack)) > 0, "odd manifest " + string(i) + " has a warning");
        ch = cutout_create(pack, 4, 4, "a");
        cutout_update(ch, 0.1);
        cutout_draw(ch);
        cutout_get_bounds(ch);
        cutout_destroy(ch);
        cutout_free(pack);
    }
    // a byte order mark in front
    pack = test_manifest(chr(65279) + head + "}");
    test_ok(pack != undefined, "a manifest with a byte order mark loads: " + cutout_get_error());
    if (pack != undefined) cutout_free(pack);
}
