"""Writes ticko.spla, the character of the demo and the tests: pictures, rig and animations are all made here.

python make_ticko.py <output folder>

The file follows docs/FORMAT.md. Like the editor, it stores each frame with finished positions: the bones and the two-joint legs are worked out here.
"""
import io, json, math, os, sys, zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ticko_art  # noqa: E402

TAU, GROUND, FPS = math.tau, 434, 24

# name: (picture, pivot, joint it hangs on, place on that joint, order, name shown)
PARTS = {
    "shadow": ("shadow", (90, 18), None, (256, 440), 0), "scarf": ("scarf", (10, 26), "body", (-30, -112), 1),
    "upper_arm_b": ("upper_arm", (17, 11), "body", (-56, -92), 2), "forearm_b": ("forearm", (24, 12), "upper_arm_b", (0, 41), 3),
    "thigh_b": ("thigh", (18, 11), "hip", (-24, -10), 4), "shin_b": ("shin", (24, 12), "thigh_b", (0, 41), 5),
    "thigh_f": ("thigh", (18, 11), "hip", (24, -10), 6), "shin_f": ("shin", (24, 12), "thigh_f", (0, 41), 7),
    "body": ("body", (74, 140), "hip", (0, 0), 8), "tank": ("tank", (42, 42), "body", (0, -64), 9), "liquid": ("liquid", (60, 20), "tank", (0, 4), 10),
    "bubble": ("bubble", (11, 11), "tank", (0, 20), 11), "glass": ("glass", (48, 48), "tank", (0, 0), 12), "collar": ("collar", (52, 17), "body", (0, -118), 13),
    "antenna": ("antenna", (18, 60), "head", (0, -102), 14), "head": ("head", (86, 112), "body", (0, -118), 15), "eyes": ("eyes", (48, 24), "head", (0, -44), 16),
    "upper_arm_f": ("upper_arm", (17, 11), "body", (56, -92), 17), "item": ("sword", (20, 115), "forearm_f", (0, 42), 18), "forearm_f": ("forearm", (24, 12), "upper_arm_f", (0, 41), 19),
    "grip": (None, (0, 0), "forearm_f", (0, 42), 20),
}
ORDER = ["shadow", "body", "thigh_b", "shin_b", "thigh_f", "shin_f", "scarf", "upper_arm_b", "forearm_b", "tank", "liquid", "bubble", "glass", "collar", "head", "antenna", "eyes", "upper_arm_f", "forearm_f", "item", "grip"]
COLS = 8  # columns of the scarf's mesh
MESH = [(6 + (160 - 6) * c / (COLS - 1), 4 + 44 * r) for c in range(COLS) for r in range(2)]
TRIS = [t for c in range(COLS - 1) for t in ((c * 2, c * 2 + 1, c * 2 + 2), (c * 2 + 2, c * 2 + 1, c * 2 + 3))]


def mul(m, n):
    return (m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3], m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5])


def local(x, y, rot=0, sx=1, sy=1, kx=0):
    c, s, t = math.cos(math.radians(rot)), math.sin(math.radians(rot)), math.tan(math.radians(kx))
    return (c * sx, s * sx, (c * t - s) * sy, (s * t + c) * sy, x, y)


def legs(hip, foot, a=41, b=54):
    """Angles of thigh and shin so the sole reaches `foot`, the knee to the right. 0 hangs straight down."""
    dx, dy = foot[0] - hip[0], foot[1] - hip[1]
    d = min(max(math.hypot(dx, dy), 20), a + b - 0.01)
    way = math.degrees(math.atan2(-dx, dy))
    k = math.degrees(math.acos((a * a + d * d - b * b) / (2 * a * d)))
    n = math.degrees(math.acos((a * a + b * b - d * d) / (2 * a * b)))
    return way - k, way - k + 180 - n


def frame(p):
    """One frame. `p` holds what the animation sets: see the animations below."""
    g = lambda k, d=0: p.get(k, d)
    jx, jy = 256 + g("x"), 350 + g("y")
    w = {"hip": local(jx, jy, g("lean"))}
    angles = {}
    for side, bx in (("b", -24), ("f", 24)):
        foot = g("foot_" + side, (0, 0))
        h = mul(w["hip"], (1, 0, 0, 1, bx, -10))
        angles["thigh_" + side], angles["shin_" + side] = legs((h[4], h[5]), (256 + bx + foot[0], GROUND + foot[1]))
    turn = {"body": 0, "head": g("head"), "antenna": g("antenna"), "upper_arm_b": g("arm_b", (14, -8))[0], "forearm_b": g("arm_b", (14, -8))[1], "upper_arm_f": g("arm_f", (-24, -50))[0],
            "forearm_f": g("arm_f", (-24, -50))[1], "item": g("item", 62), "liquid": g("liquid"), "scarf": g("scarf", 8)}
    squash = g("squash")
    rows = {}
    for n in ORDER:
        pic, pivot, on, (ox, oy), z = PARTS[n]
        if on is None:
            rows[n] = local(ox + g("x"), oy, 0, 1 - min(0.5, max(0, -g("y")) / 240), 1 - min(0.5, max(0, -g("y")) / 240))
        elif n in angles:
            base = mul(w[on], (1, 0, 0, 1, ox, oy))
            rows[n] = local(base[4], base[5], angles[n])
        else:
            sx = sy = 1
            kx = 0
            if n == "body":
                sx, sy = 1 + squash * 0.5, 1 - squash
            if n == "head":
                kx = g("head_skew")
            if n == "scarf":
                sx = -1
            if n == "bubble":
                ox, oy = ox + g("bubble", (0, 0))[0], oy + g("bubble", (0, 0))[1]
            if n == "liquid":
                oy += g("level")
            m = mul(w[on], local(ox, oy, turn.get(n, 0), sx, sy, kx))
            if n == "head" and squash:  # the head rides on the squashed body but keeps its shape
                m = mul(local(m[4], m[5], g("lean") + turn[n], 1, 1, kx), (1, 0, 0, 1, 0, 0))
            rows[n] = m
        w[n] = rows[n]
    out = []
    num = lambda v: round(v, 4) + 0
    for n in ORDER:
        a, b, c, d, x, y = rows[n]
        rot = math.degrees(math.atan2(b, a))
        sx = math.hypot(a, b)
        if n == "scarf":
            rot, sx = math.degrees(math.atan2(-b, -a)), -sx
        co, si = math.cos(math.radians(rot)), math.sin(math.radians(rot))
        across, sy = c * co + d * si, -c * si + d * co
        e = {"part": "part-" + n.replace("_", "-"), "x": num(x), "y": num(y), "rotation": num(rot), "skewX": num(math.degrees(math.atan2(across, sy))), "skewY": 0, "scaleX": num(sx), "scaleY": num(sy), "opacity": num(g("opacity", {}).get(n, 1))}
        if n in g("z", {}):
            e["zOffset"] = p["z"][n]
        if g("tint", None) and n != "shadow":
            e["tint"] = [num(v) for v in p["tint"]]
        if n == "eyes":
            e["state"] = "state-eyes-" + g("eyes", "open")
            if g("eyes_next", None):
                e["nextState"], e["stateMix"] = "state-eyes-" + p["eyes_next"][0], num(p["eyes_next"][1])
        if n == "scarf":
            t, size = g("wave", (0, 9))
            vs = []
            for i, (vx, vy) in enumerate(MESH):
                k = (i // 2) / (COLS - 1)
                vs.append({"x": num(vx + 3 * k * math.sin(TAU * (t - k) + 1)), "y": num(vy + size * k * math.sin(TAU * (t - k * 0.9)))})
            e["vertices"] = vs
            if math.sin(TAU * t) > 0:  # the far end is drawn last in half of the frames
                e["triangleOrder"] = list(range(len(TRIS)))[::-1]
        out.append(e)
    return out


def sway(t, a, b=0):
    return a * math.sin(TAU * (t + b))


def ease(t):
    t = min(1, max(0, t))
    return t * t * (3 - 2 * t)


def keys(t, *pts):
    """Goes softly through (time, value) pairs."""
    for (t0, v0), (t1, v1) in zip(pts, pts[1:]):
        if t <= t1:
            k = ease((t - t0) / (t1 - t0))
            return tuple(a + (b - a) * k for a, b in zip(v0, v1)) if isinstance(v0, tuple) else v0 + (v1 - v0) * k
    return pts[-1][1]


def blink(i, at):
    """Open eyes go over to closed ones and back."""
    d = i - at
    if d in (0, 1):
        return {"eyes": "open", "eyes_next": ("closed", (d + 1) / 3)}
    if d in (2, 3):
        return {"eyes": "closed"}
    if d in (4, 5):
        return {"eyes": "closed", "eyes_next": ("open", (d - 3) / 3)}
    return {"eyes": "open"}


def idle(i, n):
    t = i / n
    return {"y": sway(t, 3), "squash": sway(t, 0.02, 0.5), "head": sway(t, 2.5, -0.1), "head_skew": sway(t, 2, -0.2), "antenna": sway(t * 2, 7, -0.15), "arm_b": (14 + sway(t, 4), -10 + sway(t, 5, -0.1)),
            "arm_f": (-24 + sway(t, 4, 0.5), -52 + sway(t, 4, 0.4)), "liquid": sway(t, 4, 0.1), "level": sway(t, 1.5), "bubble": (sway(t * 2, 5) - 8, 10 - 46 * t), "wave": (t * 2, 8), "opacity": {"bubble": min(1, t * 8, (1 - t) * 8)}, **blink(i, 30)}


def walk(i, n):
    t = i / n

    def foot(o):
        u = (t + o) % 1
        if u < 0.5:
            return (34 - 136 * u, 0)
        v = (u - 0.5) * 2
        return (-34 + 68 * ease(v), -26 * math.sin(math.pi * v))
    return {"y": 2 - abs(sway(t, 7, 0.25)), "lean": 5 + sway(t * 2, 1), "head": -4 + sway(t * 2, 2, 0.1), "antenna": -10 + sway(t * 2, 10, -0.1), "arm_b": (6 + sway(t, 34), -24 + sway(t, 14)), "arm_f": (-20 - sway(t, 18), -62 - sway(t, 8)),
            "foot_f": foot(0), "foot_b": foot(0.5), "liquid": sway(t * 2, 8), "bubble": (sway(t, 12), -14), "scarf": 4, "wave": (t * 2, 12), "eyes": "open"}


def attack(i, n):
    t = i / (n - 1)
    return {"x": keys(t, (0, 0), (0.3, -12), (0.48, 26), (0.7, 22), (1, 0)), "y": keys(t, (0, 0), (0.3, 6), (0.48, 8), (1, 0)), "lean": keys(t, (0, 0), (0.3, -10), (0.48, 14), (0.7, 12), (1, 0)), "head": keys(t, (0, 0), (0.3, 6), (0.48, -10), (1, 0)),
            "head_skew": keys(t, (0, 0), (0.3, 6), (0.48, -9), (1, 0)), "antenna": keys(t, (0, 0), (0.3, 18), (0.5, -34), (0.75, 12), (1, 0)), "arm_b": keys(t, (0, (14, -10)), (0.3, (-20, -50)), (0.48, (50, -20)), (1, (14, -10))),
            "arm_f": keys(t, (0, (-24, -52)), (0.3, (-158, -40)), (0.48, (-58, -22)), (0.7, (-40, -20)), (1, (-24, -52))), "item": keys(t, (0, 62), (0.3, 20), (0.48, 150), (0.7, 160), (1, 62)),
            "foot_f": keys(t, (0, (0, 0)), (0.3, (0, 0)), (0.48, (34, 0)), (0.75, (34, 0)), (1, (0, 0))), "liquid": keys(t, (0, 0), (0.3, 14), (0.5, -18), (0.8, 6), (1, 0)), "wave": (t * 2, 12), "bubble": (6, -10), "z": {"upper_arm_f": -16, "forearm_f": -16, "item": -16} if 0.12 < t < 0.4 else {}}


def jump(i, n):
    t = i / (n - 1)
    y = keys(t, (0, 0), (0.16, 22), (0.28, -14), (0.5, -96), (0.74, -10), (0.82, 20), (1, 0))
    up = min(0, y + 8)
    return {"y": y, "squash": keys(t, (0, 0), (0.16, 0.14), (0.28, -0.1), (0.5, 0), (0.74, -0.06), (0.82, 0.14), (1, 0)), "head": keys(t, (0, 0), (0.3, -6), (0.6, 5), (1, 0)), "antenna": keys(t, (0, 0), (0.16, 10), (0.35, -30), (0.75, 24), (0.9, -12), (1, 0)),
            "arm_b": keys(t, (0, (14, -10)), (0.16, (40, 10)), (0.4, (112, 24)), (0.74, (84, 14)), (1, (14, -10))), "arm_f": keys(t, (0, (-24, -52)), (0.16, (-10, -40)), (0.4, (-112, -24)), (0.74, (-84, -20)), (1, (-24, -52))),
            "foot_f": (0, up * 0.86), "foot_b": (0, up * 0.8), "liquid": keys(t, (0, 0), (0.5, 8), (0.8, -10), (1, 0)), "level": keys(t, (0, 0), (0.2, 5), (0.45, -7), (0.8, 6), (1, 0)), "wave": (t * 1.5, 14), "scarf": keys(t, (0, 8), (0.3, -20), (0.7, 40), (1, 8)),
            "bubble": (0, -8), "eyes": "happy" if 0.3 < t < 0.75 else "open"}


def hurt(i, n):
    t = i / (n - 1)
    k = max(0, 1 - t * 1.6)
    return {"x": keys(t, (0, 0), (0.2, -22), (1, 0)), "lean": keys(t, (0, 0), (0.2, -12), (1, 0)), "head": keys(t, (0, 0), (0.2, -10), (0.5, 6), (1, 0)), "head_skew": keys(t, (0, 0), (0.2, 8), (1, 0)), "antenna": sway(t * 3, 26 * (1 - t)), "arm_b": keys(t, (0, (14, -10)), (0.2, (60, 30)), (1, (14, -10))),
            "tint": (1, 1 - 0.65 * k, 1 - 0.65 * k), "eyes": "closed", "wave": (t * 2, 12), "bubble": (0, 0), "opacity": {"body": 1}, "liquid": sway(t * 2, 16 * (1 - t))}


def cheer(i, n):
    t = i / n
    y = -abs(sway(t, 26)) + 6
    return {"y": y, "squash": max(0, 1 - abs(sway(t, 1)) * 4) * 0.09, "lean": sway(t, 4), "head": sway(t, 7), "antenna": sway(t * 2, 18, -0.2), "arm_b": (138 + sway(t * 2, 12), 18 + sway(t * 2, 14)), "arm_f": (-138 - sway(t * 2, 12), -18 - sway(t * 2, 12)), "item": 170,
            "foot_f": (0, min(0, y - 2)), "foot_b": (0, min(0, y - 2)), "liquid": sway(t * 2, 10), "bubble": (sway(t, 14), -12), "wave": (t * 3, 13), "eyes": "happy", "z": {"upper_arm_f": -10, "upper_arm_b": 0}}


ANIMS = [("idle", idle, 48, True, {}), ("walk", walk, 24, True, {0: ("step", "left"), 12: ("step", "right")}), ("attack", attack, 22, False, {6: ("swing", ""), 10: ("hit", "12")}), ("jump", jump, 28, False, {6: ("jump", ""), 22: ("land", "")}),
         ("hurt", hurt, 14, False, {0: ("ouch", "")}), ("cheer", cheer, 32, True, {16: ("cheer", "hey")})]


def manifest(pics):
    size = lambda n: {"width": pics[n].width, "height": pics[n].height}
    parts, variants = [], []
    for i, n in enumerate(ORDER):
        pic, pivot, _, _, z = PARTS[n]
        e = {"id": "part-" + n.replace("_", "-"), "key": n, "name": n.replace("_", " ").title(), "kind": "image" if pic else "empty"}
        if pic:
            e.update({"asset": f"assets/{pic}.png", **size(pic)})
        else:
            e.update({"width": 0, "height": 0, "transformOnly": True})
        e.update({"pivot": {"x": pivot[0], "y": pivot[1]}, "drawOrder": z})
        if n == "scarf":
            w, h = pics[pic].size
            e["mesh"] = {"vertices": [{"x": round(x, 4), "y": round(y, 4), "u": round(x / w, 6), "v": round(y / h, 6)} for x, y in MESH], "indices": [v for t in TRIS for v in t]}
        if n in ("liquid", "bubble"):
            e["mask"] = {"source": "part-tank", "padding": 3}
        parts.append(e)

    def variant(part, key, pic, dx=0, dy=0, rotation=0, z=0):
        variants.append({"id": f"variant-{part.replace('_', '-')}-{key}", "part": "part-" + part.replace("_", "-"), "key": key, "name": key.title(), "asset": f"assets/{pic}.png", **size(pic), "offsetX": dx, "offsetY": dy, "rotation": rotation, "zOffset": z})
        return variants[-1]["id"]
    skin = lambda sid, over: {"id": sid, "name": sid.title(), "parts": over}
    eyes = {"states": {"state-eyes-closed": variant("eyes", "closed", "eyes_closed"), "state-eyes-happy": variant("eyes", "happy", "eyes_happy"), "state-eyes-open": None}}
    skins = [skin("default", {"part-eyes": eyes})]
    for c in ("gold", "night"):
        over = {"part-eyes": eyes}
        for p in ("body", "head", "forearm_b", "forearm_f", "shin_b", "shin_f"):
            base = p.split("_")[0]
            over["part-" + p.replace("_", "-")] = {"variant": variant(p, c, f"{base}_{c}", 0, -18 if (c, base) == ("gold", "head") else 0)}
        skins.append(skin(c, over))
    skins[1]["parts"]["part-antenna"] = {"visible": False}
    skins[2]["parts"]["part-item"] = {"variant": variant("item", "wand", "wand", 0, -4)}
    states = [{"id": f"state-eyes-{k}", "part": "part-eyes", "key": k, "name": k.title()} for k in ("open", "closed", "happy")]
    anims = []
    for name, f, n, loop, events in ANIMS:
        frames = []
        for i in range(n):
            ev = [{"name": events[i][0], **({"data": events[i][1]} if events[i][1] else {})}] if i in events else []
            frames.append({"index": i, "sourceFrame": i, "parts": frame(f(i, n)), "events": ev})
        anims.append({"id": "anim-" + name, "name": name, "fps": FPS, "loop": loop, "frameCount": n, "frames": frames})
    return {"format": "spla", "version": 1, "name": "Ticko", "canvas": {"width": 512, "height": 512}, "parts": parts, "variants": variants, "states": states, "skins": skins, "animations": anims}


def save(path, man, files, method=zipfile.ZIP_STORED):
    with zipfile.ZipFile(path, "w") as z:
        for name, data in [("manifest.json", json.dumps(man, separators=(",", ":")).encode())] + files:
            info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
            info.compress_type = method
            z.writestr(info, data)


def png(im):
    b = io.BytesIO()
    im.save(b, "PNG", optimize=True)
    return b.getvalue()


if __name__ == "__main__":
    pics = ticko_art.pictures()
    out = os.path.abspath(sys.argv[1])
    save(os.path.join(out, "ticko.spla"), manifest(pics), [(f"assets/{n}.png", png(im)) for n, im in pics.items()])
    print(os.path.getsize(os.path.join(out, "ticko.spla")), "bytes")
