"""Writes tricky.spla: a small package for the self-test with everything the format knows at once, at random places.

python make_tricky.py <output folder>      writes tricky.spla and tricky_packed.spla (the same, packed again as another zip program would)
"""
import os, random, sys, zipfile

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_ticko import png, save  # noqa: E402

rnd = random.Random(7)
SIZES = {"a": (60, 40), "b": (33, 71), "c": (50, 50), "d": (80, 24), "a2": (90, 66), "b2": (33, 71), "c2": (40, 64), "d2": (64, 48), "big": (130, 130)}


def picture(name, i):
    w, h = SIZES[name]
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    colour = tuple(rnd.randrange(60, 256) for _ in range(3))
    if name in ("c", "c2", "big"):
        d.ellipse([1, 1, w - 2, h - 2], fill=colour + (255,))
    else:
        d.rectangle([0, 0, w - 1, h - 1], fill=colour + (255,))
    d.rectangle([4, 4, 12, 12], fill=(20, 20, 20, 255))
    d.rectangle([w // 2, h // 2, w - 6, h - 6], fill=(255, 255, 255, 140))
    return png(im)


def part(pid, pic, order, **more):
    w, h = SIZES[pic] if pic else (0, 0)
    return {"id": pid, "key": pid.lower(), "name": "Part " + pid, "kind": "image" if pic else "empty", **({"asset": f"assets/{pic}.png"} if pic else {}), "width": w, "height": h,
            "pivot": {"x": round(rnd.uniform(0, w), 2), "y": round(rnd.uniform(0, h), 2)}, "drawOrder": order, **more}


def variant(vid, of, pic, **more):
    w, h = SIZES[pic]
    return {"id": vid, "part": of, "key": vid.lower(), "name": "Variant " + vid, "asset": f"assets/{pic}.png", "width": w, "height": h, **more}


def grid(pic, n):
    w, h = SIZES[pic]
    vs = [{"x": round(x * w / n, 3), "y": round(y * h / n, 3), "u": x / n, "v": y / n} for y in range(n + 1) for x in range(n + 1)]
    ix = []
    for y in range(n):
        for x in range(n):
            a = y * (n + 1) + x
            ix += [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]
    return {"vertices": vs, "indices": ix}


PARTS = [part("P-1", "a", 3), part("P-2", "b", 1), part("P-3", "c", 3), part("P-4", "d", 2, mesh=grid("d", 4)), part("P-5", None, 9), part("P-6", "big", 0, visible=False), part("P-7", "c", 5, mask={"source": "P-1", "padding": 0}),
         part("P-8", "big", 6, mask={"source": "P-4", "padding": 2.5})]
VARIANTS = [variant("V-a2", "P-1", "a2", offsetX=7, offsetY=-3, rotation=25, zOffset=4), variant("V-b2", "P-2", "b2", offsetX=0, offsetY=0), variant("V-c2", "P-3", "c2", offsetX=-4, offsetY=9, rotation=-40), variant("V-d2", "P-4", "d2", offsetX=3, offsetY=5)]
STATES = [{"id": "S-one", "part": "P-3", "key": "one", "name": "One"}, {"id": "S-two", "part": "P-3", "key": "two", "name": "Two"}]
SKINS = [{"id": "default", "name": "Default", "parts": {"P-3": {"states": {"S-two": "V-c2", "S-one": None}}}},
         {"id": "K-full", "name": "Full", "parts": {"P-1": {"variant": "V-a2"}, "P-2": {"variant": "V-b2", "visible": True}, "P-4": {"variant": "V-d2"}, "P-6": {"visible": True}, "P-3": {"variant": "V-c2", "states": {"S-one": "V-c2"}}}},
         {"id": "K-less", "name": "Less", "parts": {"P-1": {"visible": False}, "P-2": {"visible": False}}}]


def frames(n, mirrored):
    out = []
    for i in range(n):
        rows = []
        for p in PARTS:
            e = {"part": p["id"], "x": round(rnd.uniform(90, 166), 3), "y": round(rnd.uniform(90, 166), 3), "rotation": round(rnd.uniform(-400, 400), 3), "skewX": round(rnd.uniform(-35, 35), 3), "skewY": round(rnd.uniform(-35, 35), 3),
                 "scaleX": round(rnd.uniform(0.5, 1.6), 3) * (rnd.choice([1, -1]) if mirrored else 1), "scaleY": round(rnd.uniform(0.5, 1.6), 3), "opacity": rnd.choice([1, 1, 0.5, 0.25])}
            if rnd.random() < 0.4:
                e["zOffset"] = rnd.randrange(-5, 6)
            if rnd.random() < 0.4:
                e["tint"] = [round(rnd.random(), 3) for _ in range(3)]
            if p["id"] == "P-3":
                e["state"] = rnd.choice(["S-one", "S-two"])
                if rnd.random() < 0.6:
                    e["nextState"], e["stateMix"] = rnd.choice(["S-one", "S-two"]), round(rnd.uniform(0.1, 0.9), 3)
            if p["id"] == "P-4" and i % 3:
                e["vertices"] = [{"x": round(v["x"] + rnd.uniform(-6, 6), 3), "y": round(v["y"] + rnd.uniform(-4, 4), 3)} for v in p["mesh"]["vertices"]]
                if i % 3 == 2:
                    order = list(range(32))
                    rnd.shuffle(order)
                    e["triangleOrder"] = order
            rows.append(e)
        out.append({"index": i, "sourceFrame": i * 2, "parts": rows, "events": [{"name": f"e{i}", "data": str(i * i)}, {"name": "tick"}] if i % 4 == 0 else []})
    return out


MAN = {"format": "spla", "version": 1, "name": "Tricky", "canvas": {"width": 256, "height": 256}, "parts": PARTS, "variants": VARIANTS, "states": STATES, "skins": SKINS, "animations": [
    {"id": "A-first", "name": "first", "fps": 10, "loop": True, "frameCount": 12, "frames": frames(12, True)}, {"id": "A-once", "name": "once", "fps": 20, "loop": False, "frameCount": 8, "frames": frames(8, False)},
    {"id": "A-single", "name": "single", "fps": 30, "loop": True, "frameCount": 1, "frames": frames(1, False)}]}

if __name__ == "__main__":
    files = [(f"assets/{n}.png", picture(n, i)) for i, n in enumerate(SIZES)]
    save(os.path.join(sys.argv[1], "tricky.spla"), MAN, files)
    save(os.path.join(sys.argv[1], "tricky_packed.spla"), MAN, files, zipfile.ZIP_DEFLATED)
