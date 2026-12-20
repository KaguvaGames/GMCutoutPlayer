// GMCutoutPlayer: opening the .spla package, which is a zip file. Names that start with __cutout are private.
//
// Nothing here trusts the file: every place is checked before it is read, because a browser reads past the end of a buffer without an error.
// Bits are taken with mod and div instead of & and >>, which are slow in browsers.

function __cutout_u16(b, at, size) {
    if (at < 0 || at + 2 > size) __cutout_fail("the file ends too early");
    return buffer_peek(b, at, buffer_u16);
}

function __cutout_u32(b, at, size) {
    if (at < 0 || at + 4 > size) __cutout_fail("the file ends too early");
    return buffer_peek(b, at, buffer_u32);
}

/// Text of a part of a buffer (UTF-8, without a byte order mark).
function __cutout_text(b, at, n) {
    if (n >= 3 && buffer_peek(b, at, buffer_u8) == 239 && buffer_peek(b, at + 1, buffer_u8) == 187 && buffer_peek(b, at + 2, buffer_u8) == 191) {
        at += 3;
        n -= 3;
    }
    if (n < 1) return "";
    var t = buffer_create(n + 1, buffer_fixed, 1), s;
    buffer_copy(b, at, n, t, 0);
    buffer_poke(t, n, buffer_u8, 0);
    buffer_seek(t, buffer_seek_start, 0);
    s = buffer_read(t, buffer_string);
    buffer_delete(t);
    return s;
}

/// Lists a zip file that lies at `at` in the buffer: { "k:name": [method, place of the data, packed size, size, crc] }.
function __cutout_zip_list(b, at, size) {
    var last = size - 22, i, p = -1, stop = max(0, last - 65535), list = {}, n, dir, e, name, limit = at + size;
    if (last < 0) __cutout_fail("this is not a .spla package");
    for (i = last; i >= stop; i--) {
        if (buffer_peek(b, at + i, buffer_u8) != 80) continue;
        if (buffer_peek(b, at + i, buffer_u32) == 101010256) {
            p = at + i;
            break;
        }
    }
    if (p < 0) __cutout_fail("this is not a .spla package, or its end is missing");
    n = __cutout_u16(b, p + 10, limit);
    dir = __cutout_u32(b, p + 16, limit);
    if (n == 65535 || dir == 4294967295) __cutout_fail("the package is too big (zip64)");
    e = at + dir;
    repeat (n) {
        if (__cutout_u32(b, e, limit) != 33639248) __cutout_fail("the list of the package is damaged");
        var flags = __cutout_u16(b, e + 8, limit), kind = __cutout_u16(b, e + 10, limit), crc = __cutout_u32(b, e + 16, limit), packed = __cutout_u32(b, e + 20, limit), full = __cutout_u32(b, e + 24, limit);
        var name_size = __cutout_u16(b, e + 28, limit), head = at + __cutout_u32(b, e + 42, limit), next = e + 46 + name_size + __cutout_u16(b, e + 30, limit) + __cutout_u16(b, e + 32, limit);
        if (next > limit) __cutout_fail("the list of the package is damaged");
        name = string_replace_all(__cutout_text(b, e + 46, name_size), "\\", "/");
        if (__cutout_u32(b, head, limit) != 67324752) __cutout_fail("'" + name + "' is damaged");
        var data = head + 30 + __cutout_u16(b, head + 26, limit) + __cutout_u16(b, head + 28, limit);
        if (data + packed > limit) __cutout_fail("'" + name + "' is cut off");
        list[$ "k:" + name] = [flags mod 2 == 1 ? -1 : kind, data, packed, full, crc];
        e = next;
    }
    return list;
}

/// Opens one entry. Returns [buffer, place, size, whether the buffer must be deleted], or undefined when there is no such entry.
function __cutout_zip_open(b, list, name) {
    var e = list[$ "k:" + name], out;
    if (e == undefined) return undefined;
    if (e[0] == -1) __cutout_fail("'" + name + "' has a password");
    if (e[0] != 0 && e[0] != 8) __cutout_fail("'" + name + "' is packed in a way that is not supported (" + string(e[0]) + ")");
    if (e[3] > __CUTOUT_BIGGEST) __cutout_fail("'" + name + "' is too big");
    if (e[0] == 0) {
        if (e[2] != e[3]) __cutout_fail("'" + name + "' is damaged");
        out = [b, e[1], e[2], false];
    }
    else out = [__cutout_inflate(b, e[1], e[2], e[3]), 0, e[3], true];
    if (e[3] > 0) {
        // GameMaker's checksum is the one of zip files with all its bits turned round.
        var crc = real(buffer_crc32(out[0], out[1], out[2]));
        if (crc != e[4] && 4294967295 - crc != e[4]) {
            if (out[3]) buffer_delete(out[0]);
            __cutout_fail("'" + name + "' is damaged (wrong checksum)");
        }
    }
    return out;
}

/// A table for a set of Huffman codes: [bits, entries], each entry is symbol * 16 + length. undefined when the codes make no sense.
function __cutout_huffman(lengths, from, n) {
    var i, k, l, most = 0, count = array_create(16, 0), next = array_create(16, 0), code = 0, left = 1, c, r, size, t;
    for (i = 0; i < n; i++) {
        l = lengths[from + i];
        count[l] += 1;
    }
    count[0] = 0;
    for (l = 1; l < 16; l++) {
        if (count[l] > 0) most = l;
        left = left * 2 - count[l];
        if (left < 0) return undefined;
    }
    if (most == 0) return [0, [-1]];
    for (l = 1; l <= most; l++) {
        code = (code + count[l - 1]) * 2;
        next[l] = code;
    }
    size = 1;
    repeat (most) size *= 2;
    t = array_create(size, -1);
    for (i = 0; i < n; i++) {
        l = lengths[from + i];
        if (l == 0) continue;
        c = next[l];
        next[l] = c + 1;
        r = 0;
        k = 1;
        repeat (l) {
            r = r * 2 + (c mod 2);
            c = c div 2;
            k *= 2;
        }
        for (; r < size; r += k) t[r] = i * 16 + l;
    }
    return [most, t];
}

/// Unpacks "deflate" data, for packages that another program zipped again: the editor itself doesn't pack.
function __cutout_inflate(b, at, packed, size) {
    static len_base = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
    static len_more = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
    static dist_base = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
    static dist_more = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
    static order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
    static fixed_len = undefined;
    static fixed_dist = undefined;
    var p2 = array_create(33, 1), i, k, n, v, e, o = 0, stop = at + packed, bb = 0, bn = 0, last = false, kind, lt, dt, lengths, ll, dd, s, far, bad = "", tl, td, bl, bd;
    for (i = 1; i < 33; i++) p2[i] = p2[i - 1] * 2;
    if (fixed_len == undefined) {
        lengths = array_create(288, 8);
        for (i = 144; i < 256; i++) lengths[i] = 9;
        for (i = 256; i < 280; i++) lengths[i] = 7;
        fixed_len = __cutout_huffman(lengths, 0, 288);
        fixed_dist = __cutout_huffman(array_create(30, 5), 0, 30);
    }
    // bb holds up to 35 bits: no div on it, which cuts to 32 bits in browsers
    var out = buffer_create(max(1, size), buffer_fixed, 1);
    while (!last && bad == "") {
        while (bn < 24 && at < stop) { bb += buffer_peek(b, at, buffer_u8) * p2[bn]; at += 1; bn += 8; }
        if (bn < 3) { bad = "ends too early"; break; }
        last = bb mod 2 == 1;
        kind = floor(bb / 2) mod 4;
        bb = floor(bb / 8);
        bn -= 3;
        if (kind == 0) {
            // plain bytes: give back the whole bytes that were taken in advance
            at -= bn div 8;
            bb = 0;
            bn = 0;
            if (at + 4 > stop) { bad = "ends too early"; break; }
            n = buffer_peek(b, at, buffer_u8) + buffer_peek(b, at + 1, buffer_u8) * 256;
            v = buffer_peek(b, at + 2, buffer_u8) + buffer_peek(b, at + 3, buffer_u8) * 256;
            at += 4;
            if (n + v != 65535 || at + n > stop || o + n > size) { bad = "has a damaged block"; break; }
            if (n > 0) buffer_copy(b, at, n, out, o);
            at += n;
            o += n;
            continue;
        }
        if (kind == 3) { bad = "has an unknown block"; break; }
        lt = fixed_len;
        dt = fixed_dist;
        if (kind == 2) {
            if (bn < 14) { bad = "ends too early"; break; }
            ll = bb mod 32 + 257;
            dd = floor(bb / 32) mod 32 + 1;
            n = floor(bb / 1024) mod 16 + 4;
            bb = floor(bb / 16384);
            bn -= 14;
            if (ll > 286 || dd > 30) { bad = "has damaged codes"; break; }
            lengths = array_create(19, 0);
            for (i = 0; i < n; i++) {
                while (bn < 24 && at < stop) { bb += buffer_peek(b, at, buffer_u8) * p2[bn]; at += 1; bn += 8; }
                k = order[i];
                lengths[k] = bb mod 8;
                bb = floor(bb / 8);
                bn -= 3;
            }
            lt = __cutout_huffman(lengths, 0, 19);
            if (bn < 0 || lt == undefined) { bad = "has damaged codes"; break; }
            if (lt[0] == 0) { bad = "has damaged codes"; break; }
            lengths = array_create(ll + dd, 0);
            bl = p2[lt[0]];
            tl = lt[1];
            i = 0;
            while (i < ll + dd) {
                while (bn < 24 && at < stop) { bb += buffer_peek(b, at, buffer_u8) * p2[bn]; at += 1; bn += 8; }
                e = tl[bb mod bl];
                if (e < 0) { bad = "has damaged codes"; break; }
                k = e mod 16;
                s = e div 16;
                bb = floor(bb / p2[k]);
                bn -= k;
                if (s < 16) {
                    lengths[i] = s;
                    i++;
                }
                else {
                    v = 0;
                    if (s == 16) {
                        if (i == 0) { bad = "has damaged codes"; break; }
                        v = lengths[i - 1];
                        n = 3 + bb mod 4;
                        k = 2;
                    }
                    else if (s == 17) { n = 3 + bb mod 8; k = 3; }
                    else { n = 11 + bb mod 128; k = 7; }
                    bb = floor(bb / p2[k]);
                    bn -= k;
                    if (i + n > ll + dd) { bad = "has damaged codes"; break; }
                    repeat (n) {
                        lengths[i] = v;
                        i++;
                    }
                }
                if (bn < 0) { bad = "ends too early"; break; }
            }
            if (bad != "") break;
            lt = __cutout_huffman(lengths, 0, ll);
            dt = __cutout_huffman(lengths, ll, dd);
            if (lt == undefined || dt == undefined) { bad = "has damaged codes"; break; }
            if (lt[0] == 0) { bad = "has damaged codes"; break; }
        }
        bl = p2[lt[0]];
        tl = lt[1];
        bd = p2[dt[0]];
        td = dt[1];
        while (true) {
            while (bn < 24 && at < stop) { bb += buffer_peek(b, at, buffer_u8) * p2[bn]; at += 1; bn += 8; }
            e = tl[bb mod bl];
            if (e < 0) { bad = "has a damaged code"; break; }
            k = e mod 16;
            s = e div 16;
            bb = floor(bb / p2[k]);
            bn -= k;
            if (bn < 0) { bad = "ends too early"; break; }
            if (s < 256) {
                if (o >= size) { bad = "is longer than it says"; break; }
                buffer_poke(out, o, buffer_u8, s);
                o++;
                continue;
            }
            if (s == 256) break;
            s -= 257;
            if (s > 28) { bad = "has a damaged code"; break; }
            k = len_more[s];
            n = len_base[s] + bb mod p2[k];
            bb = floor(bb / p2[k]);
            bn -= k;
            while (bn < 28 && at < stop) { bb += buffer_peek(b, at, buffer_u8) * p2[bn]; at += 1; bn += 8; }
            e = td[bb mod bd];
            if (e < 0) { bad = "has a damaged code"; break; }
            k = e mod 16;
            s = e div 16;
            bb = floor(bb / p2[k]);
            bn -= k;
            if (s > 29) { bad = "has a damaged code"; break; }
            k = dist_more[s];
            far = dist_base[s] + bb mod p2[k];
            bb = floor(bb / p2[k]);
            bn -= k;
            if (bn < 0) { bad = "ends too early"; break; }
            if (far > o) { bad = "points before its start"; break; }
            if (o + n > size) { bad = "is longer than it says"; break; }
            for (i = 0; i < n; i++) buffer_poke(out, o + i, buffer_u8, buffer_peek(out, o + i - far, buffer_u8));
            o += n;
        }
    }
    if (bad == "" && o != size) bad = "is shorter than it says";
    if (bad != "") {
        buffer_delete(out);
        __cutout_fail("the packed data " + bad);
    }
    return out;
}
