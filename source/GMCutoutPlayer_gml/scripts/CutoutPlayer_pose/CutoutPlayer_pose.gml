// GMCutoutPlayer: from a frame to triangles. Names that start with __cutout are private.
//
// A "look" is a skin with the variants and hidden parts a game chose. Characters with the same look share the vertex buffers of their frames,
// so a hundred of them cost little more than one.

/// The look for a skin (-1: none), chosen variants (-2: none, -1: the part's own picture) and hidden parts.
function __cutout_look(pack, skin, over, hide) {
    var k = "k:" + string(skin), i, look;
    for (i = 0; i < pack.part_count; i++) if (over[i] != -2 || hide[i]) k += "," + string(i) + "=" + string(over[i]) + (hide[i] ? "h" : "");
    look = pack.looks[$ k];
    if (look != undefined) return look;
    look = { skin: skin, over: [], hide: [], frames: array_create(array_length(pack.anim), undefined), show: array_create(pack.part_count), deep: array_create(pack.part_count) };
    array_copy(look.over, 0, over, 0, pack.part_count);
    array_copy(look.hide, 0, hide, 0, pack.part_count);
    for (i = 0; i < array_length(pack.anim); i++) look.frames[i] = array_create(pack.anim[i].n, undefined);
    // what each part shows while no sprite state is set, and its place in the order: nearly every row needs only these
    for (i = 0; i < pack.part_count; i++) {
        look.show[i] = __cutout_shows(pack, look, i, -1);
        look.deep[i] = __cutout_depth(pack, i, look.show[i]);
    }
    pack.looks[$ k] = look;
    return look;
}

/// What a part shows: the number of a variant, -1 for its own picture, -2 for nothing.
function __cutout_shows(pack, look, part, state) {
    if (look.hide[part] || pack.empty[part]) return -2;
    var skin = look.skin < 0 ? undefined : pack.skin[look.skin], v = look.over[part];
    if (skin != undefined) {
        if (skin.shown[part] < 0 ? !pack.shown[part] : skin.shown[part] == 0) return -2;
        if (v == -2 && state >= 0) v = skin.states[state] >= 0 ? skin.states[state] : -2;
        if (v == -2 && skin.variant[part] >= 0) v = skin.variant[part];
    }
    else if (!pack.shown[part]) return -2;
    if (v < 0) return pack.img[part] < 0 ? -2 : -1;
    return pack.vimg[v] < 0 ? -2 : v;
}

/// The way from a part's own pixels, measured from its pivot, to the canvas: [a, b, c, d, x, y] with x' = a x + c y + x, y' = b x + d y + y.
/// The editor scales first, then skews, then turns clockwise.
function __cutout_matrix(d, k, turn, out) {
    var r = (d[k + 3] + turn) * __CUTOUT_RAD, c = cos(r), s = sin(r), sx = d[k + 6], sy = d[k + 7];
    if (d[k + 4] == 0 && d[k + 5] == 0) {
        out[0] = c * sx;
        out[1] = s * sx;
        out[2] = -s * sy;
        out[3] = c * sy;
    }
    else {
        var tx = tan(d[k + 4] * __CUTOUT_RAD), ty = tan(d[k + 5] * __CUTOUT_RAD);
        out[0] = (c - s * ty) * sx;
        out[1] = (s + c * ty) * sx;
        out[2] = (c * tx - s) * sy;
        out[3] = (s * tx + c) * sy;
    }
    out[4] = d[k + 1];
    out[5] = d[k + 2];
}

/// Depth first, then the order of the parts.
function __cutout_depth(pack, part, v) {
    return (pack.order[part] + (v >= 0 ? pack.vz[v] : 0) + 300000) * 200001 + pack.order[part] + 100000;
}

/// The order in which the parts of a frame are drawn, back to front, as numbers of rows.
function __cutout_order(pack, look, pose) {
    var n = pose.n, d = pose.d, i, k = 0, p, v, last = 0, sorted = true, deep = look.deep, keys = array_create(n);
    for (i = 0; i < n; i++) {
        p = d[k];
        v = (d[k + 13] < 0 ? deep[p] : __cutout_depth(pack, p, __cutout_shows(pack, look, p, d[k + 13]))) + d[k + 12] * 200001;
        if (v < last) sorted = false;
        last = v;
        // parts of one depth keep the order of the file
        keys[i] = v * 4096 + i;
        k += __CUTOUT_ROW;
    }
    if (!sorted) array_sort(keys, true);
    for (i = 0; i < n; i++) keys[i] = keys[i] mod 4096;
    return keys;
}

/// Writes a pose into vertex buffers. `out` is { vb: buffers, seg: [buffer, page, page of the masks, vertices], n: used buffers }; its buffers are used again.
function __cutout_build(pack, look, pose, out) {
    static formats = __cutout_formats();
    static m = array_create(6, 0);
    var format = pack.masks ? formats[1] : formats[0], d = pose.d, order = __cutout_order(pack, look, pose), n = array_length(order), i, j, k, o, p, v, part_of, im, colour, alpha, weight, page = -1, mpage = -1, vb = -1, count = 0, total = 0;
    var a, b, c, e, tx, ty, x0, y0, x1, y1, ax, ay, bx, by, cx, cy, ex, ey, u0, v0, u1, v1, shape, mesh, cover, t, xy, w, h, idx, uv, s, show = look.show, masks = pack.masks, last_cover = undefined, last_mask = -1, last_pad = 0;
    out.n = 0;
    array_resize(out.seg, 0);
    for (o = 0; o < n; o++) {
        i = order[o];
        k = i * __CUTOUT_ROW;
        p = d[k];
        if (d[k + 8] * 10000 < 1) continue;
        colour = d[k + 9] + d[k + 10] + d[k + 11] == 3 ? c_white : make_colour_rgb(d[k + 9] * 255, d[k + 10] * 255, d[k + 11] * 255);
        // Between two sprite states both pictures are drawn, the next one below.
        for (j = d[k + 14] >= 0 && d[k + 15] > 0 ? 1 : 0; j >= 0; j--) {
            s = j == 1 ? d[k + 14] : d[k + 13];
            v = s < 0 ? show[p] : __cutout_shows(pack, look, p, s);
            if (v == -2) continue;
            weight = 1;
            if (d[k + 14] >= 0 && __cutout_shows(pack, look, p, j == 1 ? d[k + 13] : d[k + 14]) != -2) weight = j == 1 ? d[k + 15] : 1 - d[k + 15];
            else if (j == 1 && d[k + 14] >= 0) weight = 1;
            alpha = d[k + 8] * weight;
            if (alpha * 10000 < 1) continue;
            im = pack.images[v < 0 ? pack.img[p] : pack.vimg[v]];
            cover = undefined;
            if (pack.mask[p] != -1) {
                // several parts often share a mask
                if (last_cover == undefined || last_mask != pack.mask[p] || last_pad != pack.pad[p]) {
                    last_mask = pack.mask[p];
                    last_pad = pack.pad[p];
                    last_cover = __cutout_cover(pack, look, pose, last_mask, last_pad);
                }
                cover = last_cover;
                if (array_length(cover) == 0) continue;
            }
            t = cover == undefined ? (mpage < 0 ? im.page : mpage) : cover[0].page;
            if (im.page != page || t != mpage || vb < 0) {
                if (vb >= 0) {
                    vertex_end(vb);
                    array_push(out.seg, [vb, page, mpage, count]);
                }
                if (out.n >= array_length(out.vb)) array_push(out.vb, vertex_create_buffer());
                vb = out.vb[out.n];
                out.n++;
                vertex_begin(vb, format);
                page = im.page;
                mpage = t;
                count = 0;
            }
            u0 = im.u0;
            v0 = im.v0;
            u1 = im.u1;
            v1 = im.v1;
            __cutout_matrix(d, k, v < 0 ? 0 : pack.vr[v], m);
            a = m[0];
            b = m[1];
            c = m[2];
            e = m[3];
            tx = m[4];
            ty = m[5];
            mesh = pack.mesh[p];
            if (mesh == undefined && cover == undefined) {
                // a plain picture: two triangles
                w = v < 0 ? pack.pw[p] : pack.vw[v];
                h = v < 0 ? pack.ph[p] : pack.vh[v];
                x0 = v < 0 ? -pack.px[p] : pack.vx[v] - pack.px[p] - (w - pack.pw[p]) / 2;
                y0 = v < 0 ? -pack.py[p] : pack.vy[v] - pack.py[p] - (h - pack.ph[p]) / 2;
                x1 = x0 + w;
                y1 = y0 + h;
                ax = a * x0 + c * y0 + tx;
                ay = b * x0 + e * y0 + ty;
                bx = a * x1 + c * y0 + tx;
                by = b * x1 + e * y0 + ty;
                cx = a * x1 + c * y1 + tx;
                cy = b * x1 + e * y1 + ty;
                ex = a * x0 + c * y1 + tx;
                ey = b * x0 + e * y1 + ty;
                if (masks) {
                    vertex_position(vb, ax, ay); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u0, v0); vertex_float4(vb, 0, 0, 0, 0);
                    vertex_position(vb, bx, by); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u1, v0); vertex_float4(vb, 0, 0, 0, 0);
                    vertex_position(vb, cx, cy); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u1, v1); vertex_float4(vb, 0, 0, 0, 0);
                    vertex_position(vb, ax, ay); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u0, v0); vertex_float4(vb, 0, 0, 0, 0);
                    vertex_position(vb, cx, cy); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u1, v1); vertex_float4(vb, 0, 0, 0, 0);
                    vertex_position(vb, ex, ey); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u0, v1); vertex_float4(vb, 0, 0, 0, 0);
                }
                else {
                    vertex_position(vb, ax, ay); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u0, v0);
                    vertex_position(vb, bx, by); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u1, v0);
                    vertex_position(vb, cx, cy); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u1, v1);
                    vertex_position(vb, ax, ay); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u0, v0);
                    vertex_position(vb, cx, cy); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u1, v1);
                    vertex_position(vb, ex, ey); vertex_colour(vb, colour, alpha); vertex_texcoord(vb, u0, v1);
                }
                count += 6;
                continue;
            }
            shape = __cutout_shape(pack, pose, i, p, v, m);
            if (cover == undefined) {
                // a mesh: its triangles in the order of the frame
                idx = shape.idx;
                w = array_length(idx);
                xy = shape.at;
                uv = shape.uv;
                u1 -= u0;
                v1 -= v0;
                for (t = 0; t < w; t++) {
                    x0 = idx[t] * 2;
                    vertex_position(vb, xy[x0], xy[x0 + 1]);
                    vertex_colour(vb, colour, alpha);
                    vertex_texcoord(vb, u0 + uv[x0] * u1, v0 + uv[x0 + 1] * v1);
                    if (masks) vertex_float4(vb, 0, 0, 0, 0);
                }
                count += w;
            }
            else count += __cutout_masked(vb, shape, cover, colour, alpha, im);
        }
    }
    if (vb >= 0) {
        vertex_end(vb);
        array_push(out.seg, [vb, page, mpage, count]);
    }
    for (i = 0; i < array_length(out.seg); i++) total += out.seg[i][3];
    return total;
}

function __cutout_formats() {
    var out = array_create(2);
    vertex_format_begin();
    vertex_format_add_position();
    vertex_format_add_colour();
    vertex_format_add_texcoord();
    out[0] = vertex_format_end();
    vertex_format_begin();
    vertex_format_add_position();
    vertex_format_add_colour();
    vertex_format_add_texcoord();
    vertex_format_add_custom(vertex_type_float4, vertex_usage_texcoord);
    out[1] = vertex_format_end();
    return out;
}

/// The corners of a part on the canvas, their places on the picture (0..1) and its triangles: { at, uv, idx }.
/// `row` is the row of the part in the pose, `v` what it shows, `m` its matrix.
function __cutout_shape(pack, pose, row, p, v, m) {
    static square_uv = [0, 0, 1, 0, 1, 1, 0, 1];
    static square_idx = [0, 1, 2, 0, 2, 3];
    var mesh = pack.mesh[p], at, n, i, w, h, x0, y0, xx, yy, from, idx, order, t;
    if (mesh == undefined) {
        w = v < 0 ? pack.pw[p] : pack.vw[v];
        h = v < 0 ? pack.ph[p] : pack.vh[v];
        x0 = v < 0 ? -pack.px[p] : pack.vx[v] - pack.px[p] - (w - pack.pw[p]) / 2;
        y0 = v < 0 ? -pack.py[p] : pack.vy[v] - pack.py[p] - (h - pack.ph[p]) / 2;
        at = [x0, y0, x0 + w, y0, x0 + w, y0 + h, x0, y0 + h];
        for (i = 0; i < 8; i += 2) {
            xx = at[i];
            yy = at[i + 1];
            at[i] = m[0] * xx + m[2] * yy + m[4];
            at[i + 1] = m[1] * xx + m[3] * yy + m[5];
        }
        return { at: at, uv: square_uv, idx: square_idx };
    }
    // A variant of a part with a mesh is stretched over the mesh.
    n = mesh.n;
    from = mesh.xy;
    idx = mesh.idx;
    if (pose.mv != undefined) if (pose.mv[row] != undefined) from = pose.mv[row];
    if (pose.mt != undefined) if (pose.mt[row] != undefined) {
        order = pose.mt[row];
        idx = array_create(mesh.tri * 3);
        for (i = 0; i < mesh.tri; i++) {
            t = order[i] * 3;
            idx[i * 3] = mesh.idx[t];
            idx[i * 3 + 1] = mesh.idx[t + 1];
            idx[i * 3 + 2] = mesh.idx[t + 2];
        }
    }
    at = array_create(n * 2);
    x0 = (v < 0 ? 0 : pack.vx[v]) - pack.px[p];
    y0 = (v < 0 ? 0 : pack.vy[v]) - pack.py[p];
    n *= 2;
    var a = m[0], b = m[1], c = m[2], e = m[3], tx = m[4], ty = m[5];
    for (i = 0; i < n; i += 2) {
        xx = from[i] + x0;
        yy = from[i + 1] + y0;
        at[i] = a * xx + c * yy + tx;
        at[i + 1] = b * xx + e * yy + ty;
    }
    return { at: at, uv: mesh.uv, idx: idx };
}

// ---- masks --------------------------------------------------------------------------------------
//
// A part with a mask shows only where the mask's picture is. The part's triangles are cut to the shape of the mask, and each corner also gets
// its place on the mask's picture: the shader then multiplies by the alpha there. This needs no surfaces and keeps soft edges.

/// The shapes that cover a masked part: [{ at: corners, map: canvas to page, page, weight }].
function __cutout_cover(pack, look, pose, source, pad) {
    var out = [], i, j, k, v, d = pose.d, m = array_create(6), shape, im, weight, t, at, uv;
    if (source < 0) return out;
    for (i = 0; i < pose.n; i++) {
        k = i * __CUTOUT_ROW;
        if (d[k] != source) continue;
        for (j = 0; j < 2; j++) {
            if (j == 1 && (d[k + 14] < 0 || d[k + 15] <= 0)) break;
            v = __cutout_shows(pack, look, source, d[k + 13 + j]);
            if (v == -2) continue;
            weight = d[k + 14] < 0 ? 1 : (j == 1 ? d[k + 15] : 1 - d[k + 15]);
            if (weight * 10000 < 1) continue;
            t = v < 0 ? pack.img[source] : pack.vimg[v];
            im = pack.images[t];
            if (pad * 100 >= 1) im = pack.images[__cutout_image(pack, im.name, pad)];
            __cutout_matrix(d, k, v < 0 ? 0 : pack.vr[v], m);
            shape = __cutout_shape(pack, pose, i, source, v, m);
            at = shape.at;
            uv = shape.uv;
            if (pack.mesh[source] == undefined) __cutout_cover_add(out, [at[0], at[1], at[2], at[3], at[4], at[5], at[6], at[7]], uv, im, weight);
            else for (t = 0; t < array_length(shape.idx); t += 3) {
                var a = shape.idx[t] * 2, b = shape.idx[t + 1] * 2, c = shape.idx[t + 2] * 2;
                __cutout_cover_add(out, [at[a], at[a + 1], at[b], at[b + 1], at[c], at[c + 1]], [uv[a], uv[a + 1], uv[b], uv[b + 1], uv[c], uv[c + 1]], im, weight);
            }
        }
    }
    return out;
}

function __cutout_cover_add(out, at, uv, im, weight) {
    // the way from the canvas to the picture, from the first three corners
    var ax = at[2] - at[0], ay = at[3] - at[1], bx = at[4] - at[0], by = at[5] - at[1], det = ax * by - ay * bx;
    if (abs(det) * 1000 < 1) return;
    var ua = uv[2] - uv[0], va = uv[3] - uv[1], ub = uv[4] - uv[0], vb = uv[5] - uv[1], w = im.u1 - im.u0, h = im.v1 - im.v0;
    var ux = (ua * by - ub * ay) / det, uy = (ub * ax - ua * bx) / det, vx = (va * by - vb * ay) / det, vy = (vb * ax - va * bx) / det;
    var u0 = uv[0] - ux * at[0] - uy * at[1], v0 = uv[1] - vx * at[0] - vy * at[1];
    array_push(out, { at: at, side: det > 0 ? 1 : -1, page: im.page, weight: weight, map: [ux * w, uy * w, im.u0 + u0 * w, vx * h, vy * h, im.v0 + v0 * h] });
}

/// Writes the triangles of a shape, cut to each shape of the mask. Returns the number of corners.
function __cutout_masked(vb, shape, cover, colour, alpha, im) {
    var t, i, k, n = array_length(shape.idx), a, b, c, poly, q, m, total = 0, at = shape.at, uv = shape.uv, w = im.u1 - im.u0, h = im.v1 - im.v0;
    for (t = 0; t < n; t += 3) {
        a = shape.idx[t] * 2;
        b = shape.idx[t + 1] * 2;
        c = shape.idx[t + 2] * 2;
        for (k = 0; k < array_length(cover); k++) {
            q = cover[k];
            poly = __cutout_clip([at[a], at[a + 1], uv[a], uv[a + 1], at[b], at[b + 1], uv[b], uv[b + 1], at[c], at[c + 1], uv[c], uv[c + 1]], q.at, q.side);
            m = array_length(poly) div 4;
            if (m < 3) continue;
            for (i = 1; i < m - 1; i++) {
                __cutout_masked_corner(vb, poly, 0, q.map, colour, alpha * q.weight, im, w, h);
                __cutout_masked_corner(vb, poly, i, q.map, colour, alpha * q.weight, im, w, h);
                __cutout_masked_corner(vb, poly, i + 1, q.map, colour, alpha * q.weight, im, w, h);
            }
            total += (m - 2) * 3;
        }
    }
    if (total == 0) {
        // a vertex buffer must not stay empty
        repeat (3) {
            vertex_position(vb, 0, 0);
            vertex_colour(vb, c_white, 0);
            vertex_texcoord(vb, 0, 0);
            vertex_float4(vb, 0, 0, 0, 0);
        }
        total = 3;
    }
    return total;
}

function __cutout_masked_corner(vb, poly, i, map, colour, alpha, im, w, h) {
    i *= 4;
    var xx = poly[i], yy = poly[i + 1];
    vertex_position(vb, xx, yy);
    vertex_colour(vb, colour, alpha);
    vertex_texcoord(vb, im.u0 + poly[i + 2] * w, im.v0 + poly[i + 3] * h);
    vertex_float4(vb, map[0] * xx + map[1] * yy + map[2], map[3] * xx + map[4] * yy + map[5], 1, 0);
}

/// Cuts a polygon of [x, y, u, v] corners to a convex shape.
function __cutout_clip(poly, shape, side) {
    var n = array_length(shape) div 2, i, k, m, out, ax, ay, dx, dy, p, q, dp, dq, t, r, lo, hi;
    for (i = 0; i < n; i++) {
        ax = shape[i * 2];
        ay = shape[i * 2 + 1];
        r = ((i + 1) mod n) * 2;
        dx = (shape[r] - ax) * side;
        dy = (shape[r + 1] - ay) * side;
        m = array_length(poly);
        if (m < 12) return [];
        // most triangles lie wholly on one side: nothing to cut then
        lo = infinity;
        hi = -infinity;
        for (k = 0; k < m; k += 4) {
            dq = dx * (poly[k + 1] - ay) - dy * (poly[k] - ax);
            if (dq < lo) lo = dq;
            if (dq > hi) hi = dq;
        }
        if (lo >= 0) continue;
        if (hi < 0) return [];
        out = [];
        p = m - 4;
        dp = dx * (poly[p + 1] - ay) - dy * (poly[p] - ax);
        for (k = 0; k < m; k += 4) {
            q = k;
            dq = dx * (poly[q + 1] - ay) - dy * (poly[q] - ax);
            if ((dp > 0 && dq < 0) || (dp < 0 && dq > 0)) {
                t = dp / (dp - dq);
                array_push(out, lerp(poly[p], poly[q], t), lerp(poly[p + 1], poly[q + 1], t), lerp(poly[p + 2], poly[q + 2], t), lerp(poly[p + 3], poly[q + 3], t));
            }
            if (dq >= 0) array_push(out, poly[q], poly[q + 1], poly[q + 2], poly[q + 3]);
            p = q;
            dp = dq;
        }
        poly = out;
    }
    return poly;
}

// ---- between two poses --------------------------------------------------------------------------

/// The way from angle `a` to angle `b`, the short way round.
function __cutout_turn(a, b) {
    var t = (b - a) mod 360;
    if (t > 180) t -= 360;
    if (t < -180) t += 360;
    return t;
}

/// Writes the pose between `a` (t = 0) and `b` (t = 1) into `out`.
/// `same` is true between two frames of one animation: pictures and depth stay those of `a`. Else they are those of `b`, and parts that only one pose has fade.
function __cutout_between(out, a, b, t, same) {
    var n = a.n, m = b.n, i, j, k, r, o = 0, da = a.d, db = b.d, d = out.d, p, used = undefined, mesh = a.mv != undefined || b.mv != undefined || a.mt != undefined || b.mt != undefined, va, vb, q, pa = a.plain, pb = b.plain, base = same ? da : db;
    out.plain = undefined;
    out.mv = mesh ? [] : undefined;
    out.mt = mesh ? [] : undefined;
    for (i = 0; i < m; i++) {
        r = i * __CUTOUT_ROW;
        p = db[r];
        // the same part in the other pose: nearly always in the same row
        j = i;
        if (i >= n || da[i * __CUTOUT_ROW] != p) {
            for (j = 0; j < n; j++) if (da[j * __CUTOUT_ROW] == p) break;
        }
        if (j != i && used == undefined) {
            // until here every part was in the same row
            used = array_create(n, false);
            for (k = 0; k < min(i, n); k++) used[k] = true;
        }
        k = o * __CUTOUT_ROW;
        if (j >= n) {
            if (same) continue;
            array_copy(d, k, db, r, __CUTOUT_ROW);
            d[k + 8] *= t;
            if (mesh) {
                out.mv[o] = b.mv == undefined ? undefined : b.mv[i];
                out.mt[o] = b.mt == undefined ? undefined : b.mt[i];
            }
            o++;
            continue;
        }
        if (used != undefined) used[j] = true;
        q = j * __CUTOUT_ROW;
        if (pa != undefined && pb != undefined && pa[j] && pb[i]) {
            // only place and angle can differ
            array_copy(d, k, base, same ? q : r, __CUTOUT_ROW);
            d[k + 1] = da[q + 1] + (db[r + 1] - da[q + 1]) * t;
            d[k + 2] = da[q + 2] + (db[r + 2] - da[q + 2]) * t;
            if (da[q + 3] != db[r + 3]) d[k + 3] = da[q + 3] + __cutout_turn(da[q + 3], db[r + 3]) * t;
        }
        else {
            d[k] = p;
            d[k + 1] = da[q + 1] + (db[r + 1] - da[q + 1]) * t;
            d[k + 2] = da[q + 2] + (db[r + 2] - da[q + 2]) * t;
            d[k + 3] = da[q + 3] == db[r + 3] ? da[q + 3] : da[q + 3] + __cutout_turn(da[q + 3], db[r + 3]) * t;
            d[k + 4] = da[q + 4] + (db[r + 4] - da[q + 4]) * t;
            d[k + 5] = da[q + 5] + (db[r + 5] - da[q + 5]) * t;
            d[k + 6] = da[q + 6] + (db[r + 6] - da[q + 6]) * t;
            d[k + 7] = da[q + 7] + (db[r + 7] - da[q + 7]) * t;
            d[k + 8] = da[q + 8] + (db[r + 8] - da[q + 8]) * t;
            d[k + 9] = da[q + 9] + (db[r + 9] - da[q + 9]) * t;
            d[k + 10] = da[q + 10] + (db[r + 10] - da[q + 10]) * t;
            d[k + 11] = da[q + 11] + (db[r + 11] - da[q + 11]) * t;
            if (same) {
                d[k + 12] = da[q + 12];
                d[k + 13] = da[q + 13];
                d[k + 14] = da[q + 14];
                d[k + 15] = da[q + 15];
            }
            else {
                d[k + 12] = db[r + 12];
                d[k + 13] = db[r + 13];
                d[k + 14] = db[r + 14];
                d[k + 15] = db[r + 15];
            }
        }
        if (mesh) {
            va = a.mv == undefined ? undefined : a.mv[j];
            vb = b.mv == undefined ? undefined : b.mv[i];
            out.mt[o] = same ? (a.mt == undefined ? undefined : a.mt[j]) : (b.mt == undefined ? undefined : b.mt[i]);
            out.mv[o] = va == undefined ? vb : va;
            if (va != undefined && vb != undefined && va != vb) {
                var mix = array_create(array_length(va));
                for (j = 0; j < array_length(va); j++) mix[j] = va[j] + (vb[j] - va[j]) * t;
                out.mv[o] = mix;
            }
        }
        o++;
    }
    if (!same && (n != m || used != undefined)) {
        // parts that only the old pose has fade out
        for (j = 0; j < n; j++) {
            if (used != undefined) if (used[j]) continue;
            if (used == undefined && j < m) continue;
            k = o * __CUTOUT_ROW;
            array_copy(d, k, da, j * __CUTOUT_ROW, __CUTOUT_ROW);
            d[k + 8] *= 1 - t;
            if (mesh) {
                out.mv[o] = a.mv == undefined ? undefined : a.mv[j];
                out.mt[o] = a.mt == undefined ? undefined : a.mt[j];
            }
            o++;
        }
    }
    out.n = o;
    return out;
}

/// A copy of a pose that can be changed.
function __cutout_pose_copy(pose) {
    var d = [], mv = undefined, mt = undefined;
    array_copy(d, 0, pose.d, 0, pose.n * __CUTOUT_ROW);
    if (pose.mv != undefined) { mv = []; array_copy(mv, 0, pose.mv, 0, array_length(pose.mv)); }
    if (pose.mt != undefined) { mt = []; array_copy(mt, 0, pose.mt, 0, array_length(pose.mt)); }
    return { n: pose.n, d: d, mv: mv, mt: mt, plain: undefined };
}
