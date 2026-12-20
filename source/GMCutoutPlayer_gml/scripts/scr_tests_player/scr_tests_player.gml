// The self-test, second part: playing, looks, parts and drawing.

function test_note(text) {
    array_push(global.test.notes, text);
}

/// What was noted since the last call, as one text.
function test_notes() {
    var t = string_join_ext(" ", global.test.notes);
    global.test.notes = [];
    return t;
}

function test_listen(ch) {
    cutout_on(ch, "event", function(_c, _name, _data) { test_note(_name + (_data == "" ? "" : ":" + _data)); });
    cutout_on(ch, "loop", function(_c, _name) { test_note("<" + _name + ">"); });
    cutout_on(ch, "end", function(_c, _name) { test_note("[" + _name + "]"); });
}

function test_playing() {
    var pack = global.test.named[$ "tricky"], ch = cutout_create(pack, 0, 0), i, info;
    test_same(cutout_get_frame(ch), -1, "nothing plays at first");
    test_same(cutout_get_animation(ch), "", "no name at first");
    cutout_update(ch, 1);
    test_ok(!cutout_play(ch, "nothing"), "an unknown animation is refused");
    test_ok(string_pos("nothing", cutout_get_error()) > 0, "and named in the error");
    test_ok(cutout_play(ch, "A-first"), "found by its id");
    test_same(cutout_get_animation(ch), "first", "its name");
    test_ok(cutout_play(ch, "FIRST"), "found by its name in any case");
    info = cutout_get_animation_info(pack, "first");
    test_ok(info.frames == 12 && info.rate == 10 && info.loop, "facts about an animation");
    test_near(info.seconds, 1.2, "its length");
    test_same(cutout_get_animation_info(pack, "nothing"), undefined, "no facts about nothing");
    for (i = 0; i < 25; i++) {
        test_same(cutout_get_frame(ch), i mod 12, "frame after " + string(i) + " steps");
        cutout_update(ch, 0.1);
    }
    cutout_play(ch, "first");
    cutout_update(ch, 0.0999);
    test_same(cutout_get_frame(ch), 0, "just before a frame");
    cutout_update(ch, 0.0001);
    test_same(cutout_get_frame(ch), 1, "exactly on a frame");
    cutout_set_time(ch, 0.75);
    test_same(cutout_get_frame(ch), 7, "set_time");
    test_near(cutout_get_time(ch), 0.75, "get_time");
    cutout_set_time(ch, 1.2 * 3 + 0.35);
    test_same(cutout_get_frame(ch), 3, "set_time goes round");
    cutout_set_time(ch, -0.15);
    test_same(cutout_get_frame(ch), 10, "also backwards");
    cutout_set_frame(ch, 99);
    test_same(cutout_get_frame(ch), 11, "set_frame stays in the animation");
    cutout_pause(ch);
    cutout_update(ch, 1);
    test_same(cutout_get_frame(ch), 11, "a held character stays");
    cutout_pause(ch, false);
    cutout_set_speed(ch, 2);
    cutout_play(ch, "first");
    cutout_update(ch, 0.25);
    test_same(cutout_get_frame(ch), 5, "twice as fast");
    cutout_set_speed(ch, 0);
    cutout_update(ch, 5);
    test_same(cutout_get_frame(ch), 5, "speed 0 stands still");
    cutout_set_speed(ch, -1);
    cutout_play(ch, "first");
    test_same(cutout_get_frame(ch), 11, "backwards starts at the end");
    for (i = 0; i < 25; i++) {
        test_same(cutout_get_frame(ch), 11 - i mod 12, "backwards after " + string(i) + " steps");
        cutout_update(ch, 0.1);
    }
    cutout_set_speed(ch, 1);
    // the same with any length of step
    var steps = [1 / 30, 1 / 60, 1 / 144, 0.21, 0.013];
    for (i = 0; i < 5; i++) {
        cutout_play(ch, "first");
        repeat (round(2.73 / steps[i])) cutout_update(ch, steps[i]);
        test_near(cutout_get_time(ch), round(2.73 / steps[i]) * steps[i] - 2.4, "time with steps of " + string(steps[i]), 0.0005);
    }
    // once
    cutout_play(ch, "once");
    test_ok(!cutout_is_done(ch), "not over at the start");
    cutout_update(ch, 0.39);
    test_ok(!cutout_is_done(ch) && cutout_get_frame(ch) == 7, "the last frame shows its full time");
    cutout_update(ch, 0.02);
    test_ok(cutout_is_done(ch) && cutout_get_frame(ch) == 7, "then it is over and stays there");
    cutout_update(ch, 5);
    test_same(cutout_get_frame(ch), 7, "for good");
    cutout_play(ch, "once", true);
    cutout_update(ch, 0.41);
    test_ok(!cutout_is_done(ch) && cutout_get_frame(ch) == 0, "a loop by argument");
    cutout_play(ch, "first", false, 0, 1.15);
    test_same(cutout_get_frame(ch), 11, "a start time by argument");
    cutout_update(ch, 0.1);
    test_ok(cutout_is_done(ch), "once by argument");
    // one after the other
    cutout_play(ch, "once");
    cutout_queue(ch, "first");
    cutout_queue(ch, "single");
    cutout_update(ch, 0.4 + 0.35);
    test_ok(cutout_get_animation(ch) == "first" && cutout_get_frame(ch) == 3, "the next one takes the time that was left");
    cutout_update(ch, 0.9);
    test_same(cutout_get_animation(ch), "single", "a loop goes on to the next at its end");
    test_ok(!cutout_queue(ch, "nothing"), "an unknown animation can't wait");
    cutout_stop(ch);
    test_same(cutout_get_frame(ch), -1, "stop shows nothing");
    test_ok(cutout_queue(ch, "once") && cutout_get_animation(ch) == "once", "with nothing playing the queue starts at once");
    cutout_play(ch, "single");
    cutout_update(ch, 100);
    test_same(cutout_get_frame(ch), 0, "one frame, many rounds");
    cutout_destroy(ch);
    cutout_update(ch, 1);
    cutout_draw(ch);
    cutout_destroy(ch);
    test_ok(!cutout_play(ch, "first"), "a destroyed character does not play");
}

function test_events() {
    var pack = global.test.named[$ "tricky"], ch = cutout_create(pack, 0, 0);
    test_listen(ch);
    test_notes();
    cutout_play(ch, "first");
    test_same(test_notes(), "e0:0 tick", "the first frame's events come at the start");
    cutout_update(ch, 0.35);
    test_same(test_notes(), "", "nothing between");
    cutout_update(ch, 0.1);
    test_same(test_notes(), "e4:16 tick", "frame 4");
    cutout_update(ch, 1.2);
    test_same(test_notes(), "e8:64 tick <first> e0:0 tick e4:16 tick", "a long step leaves nothing out");
    cutout_set_frame(ch, 8);
    test_same(test_notes(), "e8:64 tick", "set_frame sends that frame's events");
    cutout_set_speed(ch, -1);
    cutout_update(ch, 0.95);
    test_same(test_notes(), "e4:16 tick e0:0 tick <first>", "backwards");
    cutout_set_speed(ch, 1);
    cutout_play(ch, "once");
    cutout_update(ch, 1);
    test_same(test_notes(), "e0:0 tick e4:16 tick [once]", "the end comes once");
    cutout_update(ch, 1);
    test_same(test_notes(), "", "and not again");
    cutout_play(ch, "first", true, 0, 0.5);
    cutout_update(ch, 1.2 * 3);
    test_same(string_count("<first>", test_notes()), 3, "three rounds in one step");
    cutout_play(ch, "single");
    test_notes();
    cutout_update(ch, 1000);
    test_ok(array_length(global.test.notes) <= 30003, "a huge step has a limit");
    test_notes();
    // a function that changes the character
    cutout_on(ch, "event", function(_c, _name, _data) {
        test_note(_name);
        if (_name == "e4") cutout_play(_c, "once");
    });
    cutout_play(ch, "first");
    cutout_update(ch, 1.1);
    test_same(test_notes(), "e0 tick e4 e0 tick", "an event plays another animation");
    test_ok(cutout_get_animation(ch) == "once" && cutout_get_frame(ch) == 0, "and the old step ends there");
    cutout_on(ch, "event", undefined);
    cutout_on(ch, "end", function(_c, _name) { cutout_destroy(_c); });
    cutout_update(ch, 3);
    test_ok(ch.freed, "a character may be destroyed in its own function");
    test_ok(!cutout_on(ch, "nothing", undefined), "an unknown kind is refused");
    test_notes();
    var names = cutout_get_names(global.test.named[$ "ticko"], "events");
    test_ok(array_contains(names, "hit") && array_contains(names, "step"), "the names of all events");
}

function test_mixing() {
    var pack = global.test.named[$ "ticko"], ch = cutout_create(pack, 0, 0, "idle"), second = cutout_create(pack, 0, 0, "jump"), a, b, c, i, k, worst = 0;
    cutout_set_frame(ch, 10);
    a = cutout_part_get(ch, "head");
    b = cutout_part_get(second, "head");
    cutout_play(ch, "jump", false, 0.5);
    c = cutout_part_get(ch, "head");
    test_near(c.x, a.x, "going over starts at the old pose", 0.01);
    test_near(c.y, a.y, "also in y", 0.01);
    cutout_update(ch, 0.25);
    cutout_update(second, 0.25);
    b = cutout_part_get(second, "head");
    c = cutout_part_get(ch, "head");
    test_ok(c.y > min(a.y, b.y) - 8 && c.y < max(a.y, b.y) + 8, "half way it is between them");
    cutout_update(ch, 0.26);
    cutout_update(second, 0.26);
    b = cutout_part_get(second, "head");
    c = cutout_part_get(ch, "head");
    test_near(c.y, b.y, "then only the new one is left", 0.001);
    test_ok(ch.shared, "and it uses shared triangles again");
    // another change while the first goes on must not jump
    cutout_play(ch, "walk", true, 0.4);
    cutout_update(ch, 0.1);
    a = cutout_part_get(ch, "forearm_f");
    cutout_play(ch, "idle", true, 0.4);
    b = cutout_part_get(ch, "forearm_f");
    test_near(a.x, b.x, "a second change starts where it is", 0.01);
    test_near(a.angle, b.angle, "also the angle", 0.01);
    a = b;
    for (i = 0; i < 60; i++) {
        cutout_update(ch, 1 / 120);
        b = cutout_part_get(ch, "body");
        if (i > 0) worst = max(worst, point_distance(a.x, a.y, b.x, b.y));
        a = b;
    }
    test_ok(worst < 6, "and goes over without a jump: " + string(worst));
    // the short way round
    test_near(__cutout_turn(350, 10), 20, "over 360");
    test_near(__cutout_turn(10, 350), -20, "and back");
    test_near(__cutout_turn(-170, 190), 0, "a full turn is none");
    // parts that only one pose has
    k = __CUTOUT_ROW;
    var pa = { n: 2, d: array_create(k * 2, 0), plain: undefined, mv: undefined, mt: undefined }, pb = { n: 2, d: array_create(k * 2, 0), plain: undefined, mv: undefined, mt: undefined }, out = { n: 0, d: [], plain: undefined, mv: undefined, mt: undefined };
    pa.d[0] = 1; pa.d[8] = 1; pa.d[k] = 2; pa.d[k + 8] = 1;
    pb.d[0] = 2; pb.d[8] = 0.5; pb.d[k] = 3; pb.d[k + 8] = 1;
    __cutout_between(out, pa, pb, 0.25, false);
    test_same(out.n, 3, "both poses' parts are there");
    for (i = 0; i < out.n; i++) {
        var part = out.d[i * k], op = out.d[i * k + 8];
        test_near(op, part == 1 ? 0.75 : (part == 2 ? 0.875 : 0.25), "alpha of part " + string(part));
    }
    pa.n = 1;
    __cutout_between(out, pa, pb, 0.25, false);
    test_same(out.n, 3, "poses of different length");
    pa.n = 2;
    pa.d[0] = 2;
    pa.d[k] = 1;
    pb.n = 1;
    __cutout_between(out, pa, pb, 0.25, false);
    test_ok(out.n == 2 && out.d[k] == 1, "a shorter new pose: the rest fades");
    test_near(out.d[k + 8], 0.75, "by the right share");
    pb.n = 0;
    __cutout_between(out, pa, pb, 0.25, false);
    test_same(out.n, 2, "from something to nothing");
    cutout_destroy(ch);
    cutout_destroy(second);
}

function test_smooth() {
    var pack = global.test.named[$ "ticko"], ch = cutout_create(pack, 0, 0, "walk"), a, b, c;
    cutout_set_frame(ch, 3);
    a = cutout_part_get(ch, "shin_f");
    cutout_set_frame(ch, 4);
    b = cutout_part_get(ch, "shin_f");
    cutout_set_time(ch, 3.5 / 24);
    c = cutout_part_get(ch, "shin_f");
    test_near(c.x, a.x, "between frames the earlier one shows");
    cutout_set_smooth(ch, true);
    c = cutout_part_get(ch, "shin_f");
    test_near(c.x, (a.x + b.x) / 2, "smooth: half way", 0.001);
    test_near(c.angle, (a.angle + b.angle) / 2, "smooth: half the turn", 0.001);
    test_ok(!ch.shared, "smooth needs its own triangles");
    cutout_set_frame(ch, 0);
    a = cutout_part_get(ch, "shin_f");
    cutout_set_time(ch, 23.5 / 24);
    c = cutout_part_get(ch, "shin_f");
    cutout_set_frame(ch, 23);
    b = cutout_part_get(ch, "shin_f");
    test_near(c.x, (a.x + b.x) / 2, "from the last frame to the first in a loop", 0.001);
    cutout_play(ch, "attack");
    cutout_set_time(ch, 21.5 / 24);
    c = cutout_part_get(ch, "body");
    cutout_set_frame(ch, 21);
    b = cutout_part_get(ch, "body");
    test_near(c.x, b.x, "the last frame stays without a loop", 0.001);
    cutout_set_smooth(ch, false);
    cutout_part_get(ch, "body");
    test_ok(ch.shared, "and shared again when it is off");
    cutout_destroy(ch);
}

/// What a part shows: "" for nothing, "own", or the name of a variant.
function test_shows(ch, part, state = -1) {
    var v = __cutout_shows(ch.pack, __cutout_get_look(ch), __cutout_find(ch.pack.parts, part), state);
    return v == -2 ? "" : (v == -1 ? "own" : ch.pack.variants.names[v]);
}

function test_looks() {
    var pack = global.test.named[$ "ticko"], tricky = global.test.named[$ "tricky"], ch = cutout_create(pack, 0, 0, "idle"), names = cutout_get_names(pack, "skins"), n;
    test_same(string_join_ext(",", names), "Default,Gold,Night", "names of the skins");
    names[0] = "changed";
    names = cutout_get_names(pack, "skins");
    test_same(names[0], "Default", "the list is a copy");
    test_same(string_join_ext(",", cutout_get_names(pack, "variants", "item")), "Wand", "variants of a part");
    test_same(array_length(cutout_get_names(pack, "animations")), 6, "names of the animations");
    test_same(array_length(cutout_get_names(pack, "parts")), 21, "names of the parts");
    test_same(array_length(cutout_get_names(pack, "states")), 3, "names of the states");
    test_same(array_length(cutout_get_names(pack, "nothing")), 0, "no names of nothing");
    test_same(test_shows(ch, "body"), "own", "without a skin");
    test_ok(cutout_set_skin(ch, "gold"), "by key");
    test_same(test_shows(ch, "body"), "Gold", "a skin's variant");
    test_same(test_shows(ch, "antenna"), "", "a skin hides a part");
    test_ok(!cutout_set_skin(ch, "red"), "an unknown skin is refused");
    test_same(test_shows(ch, "body"), "Gold", "and changes nothing");
    test_ok(cutout_set_variant(ch, "body", "night"), "a variant by hand");
    test_same(test_shows(ch, "body"), "Night", "goes over the skin");
    test_ok(cutout_set_variant(ch, "body", ""), "the own picture by hand");
    test_same(test_shows(ch, "body"), "own", "goes over the skin too");
    test_ok(!cutout_set_variant(ch, "body", "wand"), "a variant of another part is refused");
    test_ok(!cutout_set_variant(ch, "nothing", "wand"), "an unknown part is refused");
    cutout_clear_variant(ch, "body");
    test_same(test_shows(ch, "body"), "Gold", "back to the skin");
    cutout_set_variant(ch, "item", "wand");
    cutout_set_variant(ch, "head", "night");
    cutout_clear_variant(ch);
    test_ok(test_shows(ch, "item") == "own" && test_shows(ch, "head") == "Gold", "all back to the skin");
    cutout_part_set_visible(ch, "item", false);
    test_same(test_shows(ch, "item"), "", "hidden by hand");
    test_ok(cutout_part_get(ch, "item") != undefined && !cutout_part_get(ch, "item").visible, "a hidden part still has a place");
    cutout_part_set_visible(ch, "item", true);
    cutout_set_skin(ch, "");
    test_same(test_shows(ch, "body"), "own", "no skin");
    n = array_length(struct_get_names(pack.looks));
    cutout_set_skin(ch, "gold");
    __cutout_get_look(ch);
    cutout_set_skin(ch, "");
    __cutout_get_look(ch);
    test_same(array_length(struct_get_names(pack.looks)), n, "the same look is made once");
    cutout_destroy(ch);
    // states
    ch = cutout_create(tricky, 0, 0, "first", "Default");
    test_same(test_shows(ch, "P-3", 0), "own", "a state without a picture of its own");
    test_same(test_shows(ch, "P-3", 1), "Variant V-c2", "a state with one");
    test_same(test_shows(ch, "P-6"), "", "a part the editor hid");
    test_same(test_shows(ch, "P-5"), "", "an empty part");
    cutout_set_skin(ch, "Full");
    test_same(test_shows(ch, "P-6"), "own", "a skin shows it");
    test_same(test_shows(ch, "P-3", 1), "Variant V-c2", "a state without an entry takes the skin's variant");
    cutout_set_variant(ch, "P-3", "");
    test_same(test_shows(ch, "P-3", 0), "own", "by hand goes over states");
    cutout_destroy(ch);
}

function test_parts() {
    var pack = global.test.named[$ "ticko"], ch = cutout_create(pack, 600, 400, "idle"), p, q, r, box, i;
    p = cutout_part_get(ch, "grip");
    test_ok(p != undefined, "an empty part has a place");
    test_same(cutout_part_get(ch, "nothing"), undefined, "an unknown part has none");
    var row = pack.anim[0].frames[0].d, k = 0;
    while (row[k] != __cutout_find(pack.parts, "grip")) k += __CUTOUT_ROW;
    test_near(p.x, 600 + row[k + 1] - 256, "place in x");
    test_near(p.y, 400 + row[k + 2] - 256, "place in y");
    test_near(p.angle, -row[k + 3], "angle the GameMaker way");
    ch.xscale = -2;
    ch.yscale = 2;
    q = cutout_part_get(ch, "grip");
    test_near(q.x, 600 - (row[k + 1] - 256) * 2, "mirrored in x");
    test_near(q.angle, row[k + 3], "mirrored angle");
    test_near(q.xscale, -2 * row[k + 6], "mirrored scale", 0.01);
    ch.angle = 90;
    q = cutout_part_get(ch, "grip");
    test_near(q.x, 600 + (row[k + 2] - 256) * 2, "turned by 90 degrees, x", 0.01);
    test_near(q.y, 400 + (row[k + 1] - 256) * 2, "turned by 90 degrees, y", 0.01);
    ch.xscale = 1;
    ch.yscale = 1;
    ch.angle = 0;
    cutout_set_origin(pack, 256, 434);
    q = cutout_part_get(ch, "grip");
    test_near(q.y, p.y - 178, "another origin");
    r = cutout_canvas_to_room(ch, 256, 434);
    test_ok(r[0] == 600 && r[1] == 400, "the origin is at x and y");
    // moving
    var arm = ["upper_arm_f", "forearm_f", "item", "grip"], elbow = cutout_part_get(ch, "forearm_f"), shoulder = cutout_part_get(ch, "upper_arm_f"), hand = cutout_part_get(ch, "grip");
    test_ok(cutout_part_move(ch, arm, 0, 0, 90), "a whole arm turns");
    p = cutout_part_get(ch, "upper_arm_f");
    q = cutout_part_get(ch, "grip");
    test_near(p.x, shoulder.x, "the shoulder stays");
    test_near(p.angle, shoulder.angle + 90, "it turns counterclockwise");
    test_near(q.x, shoulder.x + (hand.y - shoulder.y), "the hand goes along, x");
    test_near(q.y, shoulder.y - (hand.x - shoulder.x), "the hand goes along, y");
    cutout_part_move(ch, arm, 5, -7, 0, 2);
    q = cutout_part_get(ch, "grip");
    test_near(q.x, shoulder.x + (hand.x - shoulder.x) * 2 + 5, "grow and move, x");
    test_near(q.y, shoulder.y + (hand.y - shoulder.y) * 2 - 7, "grow and move, y");
    cutout_part_move(ch, "forearm_f", 0, 0, 10);
    test_same(array_length(ch.moved), 2, "two moves at once");
    cutout_part_move(ch, arm);
    cutout_part_move(ch, "forearm_f");
    q = cutout_part_get(ch, "grip");
    test_ok(abs(q.x - hand.x) < 0.001 && ch.shared, "without numbers it ends");
    test_ok(!cutout_part_move(ch, ["head", "nothing"], 5), "an unknown part is refused");
    test_ok(!cutout_part_move(ch, [], 5), "no part is refused");
    // boxes and touching
    box = cutout_get_bounds(ch);
    test_ok(box[0] < 600 && box[2] > 600 && box[1] < 100 && box[3] > 400 && box[3] < 430, "the box around it: " + string(box));
    p = cutout_get_bounds(ch, "head");
    test_ok(p[0] >= box[0] && p[2] <= box[2] && p[2] - p[0] > 150 && p[2] - p[0] < 200, "the box around the head");
    q = cutout_part_get(ch, "eyes");
    test_same(cutout_part_at(ch, q.x, q.y), "Eyes", "the part in front");
    test_same(cutout_part_at(ch, 20, 20), "", "nothing there");
    cutout_part_set_visible(ch, "eyes", false);
    test_same(cutout_part_at(ch, q.x, q.y), "Head", "the part behind a hidden one");
    ch.xscale = 0;
    test_same(cutout_part_at(ch, q.x, q.y), "", "a flat character can't be touched");
    cutout_destroy(ch);
    test_same(cutout_part_get(ch, "head"), undefined, "a destroyed one has no places");
    cutout_set_origin(pack, 256, 256);
    // the boxes are those of all corners
    for (i = 0; i < 3; i++) {
        ch = cutout_create(global.test.named[$ "tricky"], 0, 0, "first", "Full");
        cutout_set_frame(ch, i);
        box = cutout_get_bounds(ch);
        test_ok(box[2] - box[0] > 50 && box[3] - box[1] > 50, "a box with turned and skewed parts");
        cutout_destroy(ch);
    }
}

/// The colour of a pixel as [r, g, b, a].
function test_pixel(s, px, py) {
    var c = surface_getpixel_ext(s, px, py);
    return [c & 255, (c >> 8) & 255, (c >> 16) & 255, (c >> 24) & 255];
}

function test_total(s) {
    var w = surface_get_width(s), h = surface_get_height(s), b = buffer_create(w * h * 4, buffer_fixed, 1), i, t = 0;
    buffer_get_surface(b, s, 0);
    for (i = 0; i < w * h * 4; i += 28) t += buffer_peek(b, i - i mod 4 + (i div 4) mod 3, buffer_u8);
    buffer_delete(b);
    return t;
}

function test_drawing() {
    var pack = global.test.named[$ "ticko"], ch = cutout_create(pack, 256, 256, "idle"), s = surface_create(512, 512), a, b, c, base, i, second, list;
    // everything that was set stays set
    surface_set_target(s);
    draw_clear(c_black);
    gpu_set_blendmode_ext_sepalpha(bm_src_alpha, bm_one, bm_one, bm_one);
    gpu_set_tex_filter(false);
    var m = matrix_build(0, 0, 0, 0, 0, 0, 0.5, 0.5, 1);
    matrix_set(matrix_world, m);
    cutout_draw(ch);
    a = gpu_get_blendmode_ext_sepalpha();
    test_ok(a[0] == bm_src_alpha && a[1] == bm_one && a[2] == bm_one && a[3] == bm_one, "the blend mode stays");
    test_ok(!gpu_get_tex_filter(), "the filter stays");
    test_ok(shader_current() == -1, "no shader stays set");
    a = matrix_get(matrix_world);
    test_ok(a[0] == 0.5 && a[5] == 0.5, "the world matrix stays");
    matrix_set(matrix_world, matrix_build_identity());
    gpu_set_blendmode(bm_normal);
    surface_reset_target();
    b = test_pixel(s, 200, 150);
    test_ok(b[0] + b[1] + b[2] == 0, "a world matrix that makes it half as big: nothing beyond");
    b = test_pixel(s, 128, 100);
    test_ok(b[0] + b[1] + b[2] > 0, "and something inside");
    // colour and alpha
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    cutout_draw(ch);
    surface_reset_target();
    base = test_pixel(s, 256, 120);
    test_ok(base[3] >= 250, "the head is solid");
    ch.alpha = 0.5;
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    cutout_draw(ch);
    surface_reset_target();
    c = test_pixel(s, 256, 120);
    test_near(c[3], 127, "half of the alpha", 4);
    test_near(c[2], base[2] / 2, "and the colour with it", 4);
    ch.alpha = 1;
    ch.colour = make_colour_rgb(255, 128, 0);
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    cutout_draw(ch);
    surface_reset_target();
    c = test_pixel(s, 256, 120);
    test_ok(abs(c[0] - base[0]) < 4 && abs(c[1] - base[1] / 2) < 4 && c[2] == 0, "a colour multiplies");
    ch.colour = c_white;
    // the same with its own triangles as with shared ones
    surface_set_target(s);
    draw_clear(c_black);
    cutout_draw(ch);
    surface_reset_target();
    a = test_total(s);
    cutout_part_move(ch, "shadow", 0, 0, 360);
    surface_set_target(s);
    draw_clear(c_black);
    cutout_draw(ch);
    surface_reset_target();
    test_ok(!ch.shared, "a moved part needs its own triangles");
    b = test_total(s);
    test_ok(abs(a - b) <= a * 0.0005, "own and shared triangles look the same: " + string(a) + " and " + string(b));
    cutout_part_move(ch, "shadow");
    // a list is the same as one by one
    second = cutout_create(global.test.named[$ "tricky"], 120, 330, "first", "Full");
    list = [ch, second];
    surface_set_target(s);
    draw_clear(c_black);
    cutout_draw_list(list);
    surface_reset_target();
    a = test_total(s);
    surface_set_target(s);
    draw_clear(c_black);
    cutout_draw(ch);
    cutout_draw(second);
    surface_reset_target();
    test_same(test_total(s), a, "a list looks like one by one");
    cutout_draw_list([]);
    // a shader of the game
    surface_set_target(s);
    draw_clear(c_black);
    shader_set(shd_demo_grey);
    cutout_draw(ch);
    test_ok(shader_current() == shd_demo_grey, "the game's shader stays set");
    shader_reset();
    surface_reset_target();
    c = test_pixel(s, 256, 120);
    test_ok(c[0] == c[1] && c[1] == c[2] && c[0] > 20, "and is used: " + string(c));
    // one draw call for each character
    cutout_part_get(ch, "head");
    test_same(array_length(__cutout_triangles(ch).seg), 1, "one draw call for a character");
    // hard pixels
    cutout_set_filter(pack, false);
    test_shot(ch, s);
    cutout_set_filter(pack, true);
    cutout_draw_debug(ch);
    cutout_destroy(ch);
    cutout_destroy(second);
    surface_free(s);
}

function test_masks() {
    var pack = global.test.named[$ "ticko"], ch = cutout_create(pack, 256, 256, "idle"), s = surface_create(512, 512), i, p, c, outside = 0, inside = 0, n = cutout_get_names(pack, "parts"), b;
    // only the liquid: nothing may show outside the glass
    for (i = 0; i < array_length(n); i++) if (n[i] != "Liquid" && n[i] != "Tank") cutout_part_set_visible(ch, n[i], false);
    cutout_set_frame(ch, 5);
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    cutout_draw(ch);
    surface_reset_target();
    p = cutout_part_get(ch, "tank");
    b = buffer_create(512 * 512 * 4, buffer_fixed, 1);
    buffer_get_surface(b, s, 0);
    for (i = 0; i < 512 * 512; i++) if (buffer_peek(b, i * 4 + 1, buffer_u8) > 110) {
        if (point_distance(i mod 512 + 0.5, i div 512 + 0.5, p.x, p.y) > 38) outside++;
        else inside++;
    }
    test_same(outside, 0, "nothing of the liquid is outside its mask");
    test_ok(inside > 1500 && inside < 4000, "and enough inside: " + string(inside));
    buffer_delete(b);
    // without its mask's part nothing shows
    cutout_part_set_visible(ch, "Tank", false);
    surface_set_target(s);
    draw_clear_alpha(c_black, 0);
    cutout_draw(ch);
    surface_reset_target();
    test_same(test_total(s), 0, "a hidden mask hides what it masks");
    cutout_destroy(ch);
    // cutting
    c = __cutout_clip([0, 0, 0, 0, 10, 0, 1, 0, 0, 10, 0, 1], [2, 2, 4, 2, 4, 4, 2, 4], 1);
    test_same(array_length(c) div 4, 4, "a square inside a triangle");
    c = __cutout_clip([0, 0, 0, 0, 10, 0, 1, 0, 0, 10, 0, 1], [20, 20, 30, 20, 30, 30, 20, 30], 1);
    test_same(array_length(c), 0, "nothing in common");
    surface_free(s);
}

function test_memory() {
    var g = __cutout_global(), pack, ch, i, before, u, list = [], s = surface_create(64, 64);
    cutout_set_cache_limit(0);
    pack = cutout_load("tricky.spla");
    if (!test_web()) {
        // in a browser its pictures take a while, so this part is for the others
        test_ok(cutout_prepare(pack), "prepare: " + cutout_get_error());
        test_ok(cutout_get_usage().frames <= 1, "a limit of 0 keeps only what is used now");
        cutout_set_cache_limit(67108864);
        before = cutout_get_usage().frames;
        test_ok(cutout_prepare(pack, "first", "Full"), "one animation and skin");
        test_same(cutout_get_usage().frames - before, 12, "its frames are ready");
        test_ok(!cutout_prepare(pack, "nothing") && !cutout_prepare(pack, "first", "nothing"), "unknown names are refused");
        u = cutout_get_usage().bytes;
        cutout_set_cache_limit(u / 2);
        cutout_prepare(pack);
        test_ok(cutout_get_usage().bytes <= u / 2 + 100000, "the limit holds");
    }
    cutout_set_cache_limit(67108864);
    surface_set_target(s);
    for (i = 0; i < 20; i++) {
        ch = cutout_create(pack, 10, 10, "first");
        cutout_set_smooth(ch, i mod 2 == 1);
        cutout_update(ch, i * 0.07);
        cutout_draw(ch);
        array_push(list, ch);
    }
    cutout_free(pack);
    cutout_free(pack);
    cutout_draw_list(list);   // after their package is gone: nothing shows, nothing stops
    surface_reset_target();
    test_ok(!cutout_is_ready(pack), "a freed package is not ready");
    test_same(cutout_get_bounds(list[0]), undefined, "and its characters have no box");
    for (i = 0; i < 20; i++) cutout_destroy(list[i]);
    u = cutout_get_usage();
    test_same(u.packs, array_length(global.test.packs) + (global.demo.pack == undefined ? 0 : 1), "packages that are left");
    for (i = 0; i < array_length(global.test.packs); i++) cutout_free(global.test.packs[i]);
    global.test.packs = [];
    if (global.demo.pack != undefined) cutout_free(global.demo.pack);
    u = cutout_get_usage();
    test_ok(u.packs == 0 && u.frames == 0 && u.bytes == 0, "everything is given back: " + string(u));
    test_same(sprite_exists(-1), false, "still running");
    surface_free(s);
}

/// The pictures of the README: each page of the demo is set up, shown and photographed.
function test_demo_shots() {
    static frame = 0;
    var d = global.demo, plan = ["Stage", "Stage", "Aim", "Crowd"], page = min(3, frame div 100), f = frame mod 100;
    demo_screen();
    d.page = plan[page];
    d.mx = d.w * 0.78;
    d.my = d.h * 0.3;
    d.pressed = false;
    if (f == 1 && d.hero != undefined) {
        if (page == 0) cutout_play(d.hero, "walk");
        if (page == 1) {
            d.skin = "Gold";
            cutout_set_skin(d.hero, d.skin);
            cutout_play(d.hero, "cheer");
            d.debug = false;
        }
        if (page == 2) {
            d.skin = "Night";
            cutout_set_skin(d.hero, d.skin);
            cutout_play(d.hero, "idle");
        }
    }
    demo_draw();
    global.shot = f == 88 && frame < 400 ? page + 1 : 0;
    frame++;
    if (frame >= 405 && os_browser == browser_not_a_browser) game_end();
}
