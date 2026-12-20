"""A second, separate way from a .spla file to pictures, in Python with numpy, to check the GameMaker player against.

python reference.py golden  <file.spla> <out.golden.json> [every n-th frame]
python reference.py small   <file.spla> <out.pictures.json> <skin,animation,frame> ...      (pictures of 64 x 64 blocks, for the self-test)
python reference.py picture <file.spla> <skin> <animation> <frame> <out.png>      (numbers; skin -1: none)

It shares no code with the player. It was written from docs/FORMAT.md by the same people, so it finds slips, not a wrong reading of the format.
"""
import io, json, math, sys, zipfile

import numpy as np
from PIL import Image


def turned(degrees):
    r = math.radians(degrees)
    return np.array([[math.cos(r), -math.sin(r)], [math.sin(r), math.cos(r)]])


class Spla:
    def __init__(self, path):
        self.zip = zipfile.ZipFile(path)
        self.man = json.loads(self.zip.read("manifest.json"))
        self.size = (int(self.man["canvas"]["width"]), int(self.man["canvas"]["height"]))
        self.parts = {p["id"]: p for p in self.man["parts"]}
        self.variants = {v["id"]: v for v in self.man.get("variants", [])}
        self.cache = {}

    def shows(self, skin, part, state):
        """The variant, the part itself, or None."""
        over = (self.man["skins"][skin]["parts"].get(part["id"], {}) if skin >= 0 else {})
        seen = over.get("visible")
        if not (part.get("visible", True) if seen is None else seen) or part.get("kind") == "empty" or part.get("transformOnly"):
            return None
        for ref in ((over.get("states") or {}).get(state), over.get("variant")):
            if ref in self.variants:
                return self.variants[ref]
        return part

    def layers(self, skin, anim, frame):
        """Every picture of a frame, back to front: (part, row, picture, alpha, corners, depth)."""
        out = []
        for i, row in enumerate(self.man["animations"][anim]["frames"][frame]["parts"]):
            part = self.parts.get(row["part"])
            if part is None:
                continue
            now, then = self.shows(skin, part, row.get("state")), self.shows(skin, part, row.get("nextState")) if row.get("nextState") else None
            mix = row.get("stateMix", 0) if then is not None else 0
            if now is None and mix > 0:
                now, mix, then = then, 0, None
            for pic, share in ([(then, mix)] if mix > 0 else []) + [(now, 1 - mix)]:
                if pic is None or share <= 0 or row.get("opacity", 1) <= 0:
                    continue
                z = part.get("drawOrder", 0) + row.get("zOffset", 0) + (pic.get("zOffset", 0) if pic is not part else 0)
                out.append((z, part.get("drawOrder", 0), i, part, row, pic, row.get("opacity", 1) * share, self.corners(part, row, pic)))
        return sorted(out, key=lambda e: e[:3])

    def corners(self, part, row, pic):
        pivot = np.array([part["pivot"]["x"], part["pivot"]["y"]], float)
        if part.get("mesh"):
            src = row.get("vertices") or part["mesh"]["vertices"]
            pts = np.array([(v["x"], v["y"]) for v in src], float)
            if pic is not part:
                pivot -= (pic.get("offsetX", 0), pic.get("offsetY", 0))
        else:
            w, h = pic["width"], pic["height"]
            pts = np.array([(0, 0), (w, 0), (w, h), (0, h)], float)
            if pic is not part:
                pivot += (np.array([w, h]) - (part["width"], part["height"])) / 2 - (pic.get("offsetX", 0), pic.get("offsetY", 0))
        skew = np.array([[1, math.tan(math.radians(row.get("skewX", 0)))], [math.tan(math.radians(row.get("skewY", 0))), 1]])
        size = np.diag([row.get("scaleX", 1), row.get("scaleY", 1)])
        m = turned(row.get("rotation", 0) + (pic.get("rotation", 0) if pic is not part else 0)) @ skew @ size
        return (pts - pivot) @ m.T + (row["x"], row["y"])

    def golden(self, every):
        ids, out = list(self.parts), []
        for skin in range(-1, len(self.man.get("skins", []))):
            for a, anim in enumerate(self.man["animations"]):
                for f in range(0, len(anim["frames"]), every):
                    rows = []
                    for e in self.layers(skin, a, f):
                        part, at = e[3], e[7]
                        masked = 1 if part.get("mask") else 0
                        idx = [0, 1, 2, 0, 2, 3]
                        if part.get("mesh"):
                            idx = part["mesh"]["indices"]
                            idx = [idx[t * 3 + i] for t in e[4].get("triangleOrder") or range(len(idx) // 3) for i in range(3)]
                        rows.append([ids.index(part["id"]), masked, round(e[6], 4), [] if masked else [round(float(v), 3) for i in idx for v in at[i]]])
                    out.append([skin, a, f, rows])
        return {"frames": out}

    # ---- pictures

    def image(self, name, pad=0):
        if (name, pad) not in self.cache:
            a = np.asarray(Image.open(io.BytesIO(self.zip.read(name))).convert("RGBA"), dtype=float) / 255
            a = np.dstack([a[..., :3] * a[..., 3:], a[..., 3]])
            if pad:
                r, low = math.ceil(pad), np.ones(a.shape[:2])
                big = np.pad(a[..., 3], r)
                for dy in range(-r, r + 1):
                    for dx in range(-r, r + 1):
                        if dx * dx + dy * dy <= pad * pad:
                            low = np.minimum(low, big[r + dy:r + dy + a.shape[0], r + dx:r + dx + a.shape[1]])
                a = np.dstack([low] * 4)
            self.cache[name, pad] = a
        return self.cache[name, pad]

    @staticmethod
    def sample(a, u, v):
        h, w = a.shape[:2]
        x, y = np.clip(u * w - 0.5, 0, w - 1), np.clip(v * h - 0.5, 0, h - 1)
        x0, y0 = x.astype(int), y.astype(int)
        x1, y1 = np.minimum(x0 + 1, w - 1), np.minimum(y0 + 1, h - 1)
        fx, fy = (x - x0)[..., None], (y - y0)[..., None]
        return (a[y0, x0] * (1 - fx) + a[y0, x1] * fx) * (1 - fy) + (a[y1, x0] * (1 - fx) + a[y1, x1] * fx) * fy

    def fill(self, out, layer, colour, pad=0, cover=None):
        _, _, _, part, row, pic, alpha, at = layer
        a = self.image(pic["asset"], pad)
        if part.get("mesh"):
            uv = [(v["u"], v["v"]) for v in part["mesh"]["vertices"]]
            tris = [part["mesh"]["indices"][i:i + 3] for i in range(0, len(part["mesh"]["indices"]), 3)]
            tris = [tris[i] for i in row.get("triangleOrder") or range(len(tris))]
        else:
            uv, tris = [(0, 0), (1, 0), (1, 1), (0, 1)], [(0, 1, 2), (0, 2, 3)]
        taken = np.zeros(out.shape[:2], bool)
        for t in tris:
            p, q = at[list(t)], np.array([uv[i] for i in t], float)
            base = np.array([p[1] - p[0], p[2] - p[0]]).T
            if abs(np.linalg.det(base)) < 1e-9:
                continue
            x0, y0 = np.maximum(np.floor(p.min(0)).astype(int) - 1, 0)
            x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int) + 1, (out.shape[1], out.shape[0]))
            if x1 <= x0 or y1 <= y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            inv = np.linalg.inv(base)
            b1 = inv[0, 0] * (gx - p[0, 0]) + inv[0, 1] * (gy - p[0, 1])
            b2 = inv[1, 0] * (gx - p[0, 0]) + inv[1, 1] * (gy - p[0, 1])
            inside = (b1 >= 0) & (b2 >= 0) & (b1 + b2 <= 1)
            if not part.get("mesh"):  # the two halves of a picture share an edge: its pixels count once
                inside &= ~taken[y0:y1, x0:x1]
                taken[y0:y1, x0:x1] |= inside
            place = q[0] + b1[..., None] * (q[1] - q[0]) + b2[..., None] * (q[2] - q[0])
            c = self.sample(a, place[..., 0], place[..., 1]) * colour * inside[..., None]
            if cover is not None:
                c = c * cover[y0:y1, x0:x1, None]
            part_of = out[y0:y1, x0:x1]
            part_of[...] = part_of * (1 - c[..., 3:]) + c

    def picture(self, skin, anim, frame, ground):
        out = np.zeros((self.size[1], self.size[0], 4))
        out[...] = [*[c / 255 for c in ground], 1]
        layers = self.layers(skin, anim, frame)
        for e in layers:
            part, row, cover = e[3], e[4], None
            if part.get("mask"):
                cover = np.zeros(out.shape)
                for o in layers:
                    if o[3]["id"] == part["mask"]["source"]:
                        self.fill(cover, o, np.ones(4), part["mask"].get("padding", 0))
                cover = cover[..., 3]
            self.fill(out, e, np.array([*row.get("tint", [1, 1, 1]), 1]) * e[6], 0, cover)
        return Image.fromarray(np.round(np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")


if __name__ == "__main__":
    s = Spla(sys.argv[2])
    if sys.argv[1] == "golden":
        json.dump(s.golden(int(sys.argv[4]) if len(sys.argv) > 4 else 1), open(sys.argv[3], "w"), separators=(",", ":"))
    elif sys.argv[1] == "small":
        import base64
        out = []
        for job in sys.argv[4:]:
            k, a, f = (int(v) for v in job.split(","))
            im = np.asarray(s.picture(k, a, f, (96, 128, 168)), dtype=float)[..., :3]
            im = im.reshape(64, im.shape[0] // 64, 64, im.shape[1] // 64, 3).mean((1, 3))
            out.append({"skin": k, "animation": a, "frame": f, "rgb": base64.b64encode(np.round(im).astype(np.uint8).tobytes()).decode()})
        json.dump(out, open(sys.argv[3], "w"), separators=(",", ":"))
    else:
        s.picture(int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]), (96, 128, 168)).save(sys.argv[6])
