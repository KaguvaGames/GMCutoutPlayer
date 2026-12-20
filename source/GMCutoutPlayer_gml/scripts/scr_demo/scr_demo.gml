// The demo of GMCutoutPlayer: a stage for one character, aiming an arm, and a crowd. Everything is drawn on the GUI layer, so it fits any screen.

#macro DEMO_INK make_colour_rgb(30, 34, 62)
#macro DEMO_PAPER make_colour_rgb(244, 246, 252)
#macro DEMO_ACCENT make_colour_rgb(246, 132, 56)

function demo_text(xx, yy, text, colour = DEMO_INK, scale = 1.25, align = fa_left) {
    draw_set_halign(align);
    draw_set_valign(fa_middle);
    draw_set_colour(colour);
    draw_text_transformed(xx, yy, text, scale, scale, 0);
}

/// A button. True in the step it is pressed.
function demo_button(xx, yy, w, h, label, on = false) {
    var inside = point_in_rectangle(global.demo.mx, global.demo.my, xx, yy, xx + w, yy + h);
    draw_set_colour(on ? DEMO_ACCENT : DEMO_PAPER);
    draw_roundrect_ext(xx, yy, xx + w, yy + h, 14, 14, false);
    draw_set_colour(inside ? DEMO_ACCENT : DEMO_INK);
    draw_roundrect_ext(xx, yy, xx + w, yy + h, 14, 14, true);
    demo_text(xx + w / 2, yy + h / 2, label, on ? c_white : DEMO_INK, min(1.25, (w - 10) / max(1, string_width(label))), fa_center);
    return inside && global.demo.pressed;
}

/// A column of buttons with a title. Returns the label that was pressed, or "".
function demo_column(xx, yy, title, labels, current) {
    var hit = "";
    demo_text(xx + 2, yy, title, c_white, 1.1);
    for (var i = 0; i < array_length(labels); i++) if (demo_button(xx, yy + 18 + i * 46, 150, 40, labels[i], labels[i] == current)) hit = labels[i];
    return hit;
}

function demo_begin() {
    global.demo = { w: 1280, h: 720, mx: 0, my: 0, pressed: false, page: "Stage", pack: undefined, hero: undefined, message: "", crowd: [], debug: false, tags: [], time: 0, skin: "Default" };
    var d = global.demo;
    d.pack = cutout_load("ticko.spla");
    if (d.pack == undefined) {
        d.message = cutout_get_error();
        return;
    }
    cutout_set_origin(d.pack, 256, 434);   // between the feet
    d.hero = cutout_create(d.pack, 0, 0, "idle", "Default");
    cutout_on(d.hero, "event", function(_ch, _name, _data) {
        var d = global.demo, p = cutout_part_get(_ch, _name == "step" || _name == "land" ? "shadow" : "grip");
        array_push(d.tags, { text: _name + (_data == "" ? "" : " \"" + _data + "\""), px: p.x, py: p.y, age: 0 });
    });
    cutout_on(d.hero, "end", function(_ch, _name) { cutout_play(_ch, "idle", true, 0.2); });
}

/// The GUI gets the shape of the window, 720 high.
function demo_screen() {
    var d = global.demo, w = window_get_width(), h = window_get_height();
    if (os_browser != browser_not_a_browser) {
        w = browser_width;
        h = browser_height;
        if (window_get_width() != w || window_get_height() != h) window_set_size(w, h);
    }
    if (w < 1 || h < 1) return;
    d.h = 720;
    d.w = clamp(round(720 * w / h), 960, 1800);
    display_set_gui_size(d.w, d.h);
    if (surface_get_width(application_surface) != w || surface_get_height(application_surface) != h) surface_resize(application_surface, w, h);
    d.mx = device_mouse_x_to_gui(0);
    d.my = device_mouse_y_to_gui(0);
    d.pressed = device_mouse_check_button_pressed(0, mb_left);
}

function demo_stage(floor_y) {
    var d = global.demo;
    draw_rectangle_colour(0, 0, d.w, floor_y, make_colour_rgb(52, 70, 122), make_colour_rgb(52, 70, 122), make_colour_rgb(132, 158, 206), make_colour_rgb(132, 158, 206), false);
    draw_rectangle_colour(0, floor_y, d.w, d.h, make_colour_rgb(92, 112, 164), make_colour_rgb(92, 112, 164), make_colour_rgb(46, 58, 102), make_colour_rgb(46, 58, 102), false);
}

function demo_draw() {
    var d = global.demo, dt = min(delta_time / 1000000, 0.1), pages = ["Stage", "Aim", "Crowd"], i, hit;
    d.time += dt;
    demo_stage(560);
    if (d.pack == undefined) {
        demo_text(40, 60, d.message, c_white);
        return;
    }
    if (!cutout_is_ready(d.pack)) {
        demo_text(d.w / 2, 360, "Loading...", c_white, 2, fa_center);
        return;
    }
    if (d.page == "Crowd") demo_crowd(dt);
    else demo_hero(dt);
    for (i = 0; i < 3; i++) if (demo_button(d.w / 2 - 240 + i * 162, 16, 156, 42, pages[i], d.page == pages[i])) d.page = pages[i];
    if (d.page != "Crowd") {
        hit = demo_column(24, 96, "Animation", cutout_get_names(d.pack, "animations"), cutout_get_animation(d.hero));
        if (hit != "") cutout_play(d.hero, hit, undefined, 0.2);
        hit = demo_column(d.w - 174, 96, "Skin", cutout_get_names(d.pack, "skins"), d.skin);
        if (hit != "") {
            d.skin = hit;
            cutout_set_skin(d.hero, hit);
        }
        if (demo_button(d.w - 174, 290, 150, 40, "Wand", test_shows(d.hero, "item") == "Wand")) {
            if (test_shows(d.hero, "item") == "Wand") cutout_set_variant(d.hero, "item", "");
            else cutout_set_variant(d.hero, "item", "Wand");
        }
        if (demo_button(d.w - 174, 336, 150, 40, "Smooth", d.hero.smooth)) cutout_set_smooth(d.hero, !d.hero.smooth);
        if (demo_button(d.w - 174, 382, 150, 40, "Show shapes", d.debug)) d.debug = !d.debug;
    }
}

function demo_hero(dt) {
    var d = global.demo, ch = d.hero, i, t, p, arm = ["upper_arm_f", "forearm_f", "item", "grip"], held = ["item", "grip"];
    ch.x = d.w / 2 - 20;
    ch.y = 600;
    ch.xscale = 1.1;
    ch.yscale = 1.1;
    if (d.page == "Aim") {
        // first the whole arm turns as one piece, then the sword or wand turns in the hand: both point at the mouse
        cutout_part_move(ch, arm);
        cutout_part_move(ch, held);
        p = cutout_part_get(ch, "upper_arm_f");
        t = cutout_part_get(ch, "grip");
        cutout_part_move(ch, arm, 0, 0, angle_difference(point_direction(p.x, p.y, d.mx, d.my), point_direction(p.x, p.y, t.x, t.y)));
        t = cutout_part_get(ch, "item");
        cutout_part_move(ch, held, 0, 0, angle_difference(point_direction(t.x, t.y, d.mx, d.my), t.angle + 90));   // its picture points up
        cutout_part_move(ch, ["head", "eyes", "antenna"], 0, 0, clamp(angle_difference(point_direction(ch.x, 300, d.mx, d.my), 0) * 0.12, -10, 10));
        demo_text(d.w / 2, 660, "cutout_part_move turns the arm as one piece, then the item in the hand. Move the mouse.", c_white, 1.1, fa_center);
        draw_set_colour(DEMO_ACCENT);
        draw_circle(d.mx, d.my, 14, true);
        draw_circle(d.mx, d.my, 3, false);
    }
    else {
        cutout_part_move(ch, arm);
        cutout_part_move(ch, held);
        cutout_part_move(ch, ["head", "eyes", "antenna"]);
        demo_text(d.w / 2, 660, "Frame " + string(cutout_get_frame(ch)) + "   Part under the mouse: " + cutout_part_at(ch, d.mx, d.my), c_white, 1.1, fa_center);
    }
    cutout_update(ch, dt);
    cutout_draw(ch);
    if (d.debug) cutout_draw_debug(ch);
    for (i = array_length(d.tags) - 1; i >= 0; i--) {
        t = d.tags[i];
        t.age += dt;
        if (t.age > 0.8) {
            array_delete(d.tags, i, 1);
            continue;
        }
        draw_set_alpha(min(1, (0.8 - t.age) * 4));
        demo_text(t.px, t.py - 30 - t.age * 50, t.text, make_colour_rgb(255, 232, 150), 1.5, fa_center);
        draw_set_alpha(1);
    }
}

function demo_crowd(dt) {
    var d = global.demo, n = 300, i, ch, anims = ["idle", "walk", "cheer", "jump", "attack"], skins = ["Default", "Gold", "Night"], t0;
    while (array_length(d.crowd) < n) {
        i = array_length(d.crowd);
        ch = cutout_create(d.pack, 0, 0, anims[(i * 7) mod 5], skins[(i * 5) mod 3]);
        cutout_play(ch, anims[(i * 7) mod 5], true, 0, (i * 0.37) mod 0.8);
        array_push(d.crowd, ch);
    }
    t0 = get_timer();
    for (i = 0; i < n; i++) {
        ch = d.crowd[i];
        var row = i div 30;
        ch.x = ((i mod 30) + 0.5 + (row mod 2) * 0.5) / 30.5 * d.w;
        ch.y = 250 + row * 50;
        ch.xscale = (0.22 + row * 0.018) * (i mod 2 == 0 ? 1 : -1);
        ch.yscale = 0.22 + row * 0.018;
        cutout_update(ch, dt);
    }
    cutout_draw_list(d.crowd);
    t0 = get_timer() - t0;
    demo_text(20, 96, string(n) + " characters: " + string_format(t0 / 1000, 1, 2) + " ms, " + string(fps) + " frames a second", c_white);
}

// ---- measuring ----------------------------------------------------------------------------------

function demo_speed_note(s, line) {
    array_push(s.lines, line);
    show_debug_message("[cutoutplayer] " + line);
    if (os_browser != browser_not_a_browser) return;
    var f = file_text_open_append("cutoutplayer_log.txt");
    file_text_write_string(f, line);
    file_text_writeln(f);
    file_text_close(f);
}

function demo_speed_begin() {
    var counts = [1, 50, 200, 1000], modes = ["shared", "changing", "smooth"], m, i;
    global.speed = { rows: [], at: 0, frame: 0, sum_u: 0, sum_d: 0, sum_f: 0, best_u: infinity, best_d: infinity, list: [], lines: [], done: false, quit_in: 30, ready: false };
    if (os_browser == browser_not_a_browser && file_exists("cutoutplayer_log.txt")) file_delete("cutoutplayer_log.txt");
    for (m = 0; m < 3; m++) for (i = 0; i < 4; i++) if (m == 0 || i < 3) array_push(global.speed.rows, [modes[m], counts[i]]);
    game_set_speed(os_browser == browser_not_a_browser ? 1000 : 60, gamespeed_fps);
}

function demo_speed_draw() {
    var s = global.speed, pack = global.demo.pack, i, n, mode, t0, t1, t2, frames = 60, ch;
    if (pack == undefined || !cutout_is_ready(pack)) return;
    if (s.done) {
        s.quit_in--;
        if (s.quit_in == 0 && os_browser == browser_not_a_browser) game_end();
        return;
    }
    if (!s.ready) {
        s.ready = true;
        t0 = get_timer();
        var b = cutout_load("ticko.spla");
        demo_speed_note(s, "loading ticko.spla (without waiting for a browser's pictures): " + string_format((get_timer() - t0) / 1000, 1, 1) + " ms");
        cutout_free(b);
        t0 = get_timer();
        cutout_prepare(pack);
        demo_speed_note(s, "preparing all 168 frames: " + string_format((get_timer() - t0) / 1000, 1, 1) + " ms, " + string(cutout_get_usage().bytes) + " bytes");
        var acc = 0, least = infinity;
        repeat (20) {
            t0 = get_timer();
            for (i = 0; i < 10000; i++) acc = (acc + i * 3) mod 1000;
            least = min(least, get_timer() - t0);
        }
        demo_speed_note(s, "machine: 10000 rounds of a simple loop take " + string_format(least / 1000, 1, 2) + " ms at best");
        demo_speed_note(s, "mode, characters, update best ms, drawing best ms, update ms, drawing ms, whole frame ms");
        for (i = 0; i < 1000; i++) {
            ch = cutout_create(pack, 30 + (i mod 40) * 31, 100 + (i div 40) * 24, "walk");
            ch.xscale = 0.2;
            ch.yscale = 0.2;
            cutout_update(ch, i * 0.013);
            array_push(s.list, ch);
        }
    }
    mode = s.rows[s.at][0];
    n = s.rows[s.at][1];
    if (s.frame == 0) for (i = 0; i < n; i++) {
        cutout_set_smooth(s.list[i], mode == "smooth");
        // going over from one animation to another for the whole measurement
        cutout_play(s.list[i], "walk", true, 0, (i * 0.013) mod 1);
        if (mode == "changing") cutout_play(s.list[i], "idle", true, 1000);
    }
    var part = [];
    array_copy(part, 0, s.list, 0, n);
    t0 = get_timer();
    for (i = 0; i < n; i++) cutout_update(s.list[i], 1 / 60);
    t1 = get_timer();
    cutout_draw_list(part);
    t2 = get_timer();
    if (s.frame >= 10) {
        s.sum_u += t1 - t0;
        s.sum_d += t2 - t1;
        s.best_u = min(s.best_u, t1 - t0);
        s.best_d = min(s.best_d, t2 - t1);
        s.sum_f += delta_time;
    }
    s.frame++;
    if (s.frame < frames + 10 && (s.sum_f < 5000000 || s.frame < 20)) return;   // slow ones stop after five seconds
    frames = s.frame - 10;
    demo_speed_note(s, mode + ", " + string(n) + ", " + string_format(s.best_u / 1000, 1, 3) + ", " + string_format(s.best_d / 1000, 1, 3) + ", " + string_format(s.sum_u / frames / 1000, 1, 3) + ", " + string_format(s.sum_d / frames / 1000, 1, 3) + ", " + string_format(s.sum_f / frames / 1000, 1, 3));
    s.frame = 0;
    s.sum_u = 0;
    s.sum_d = 0;
    s.best_u = infinity;
    s.best_d = infinity;
    s.sum_f = 0;
    s.at++;
    if (s.at < array_length(s.rows)) return;
    s.done = true;
    demo_speed_note(s, "RESULT=DONE");
    if (os_browser != browser_not_a_browser) test_save_text("cutoutplayer_log.txt", string_join_ext("\n", s.lines) + "\n");
}
