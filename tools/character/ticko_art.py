"""Draws the pictures of Ticko, the little robot of the demo. Everything is made here by code: no picture comes from elsewhere."""
from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 4  # drawn four times as big, then made smaller
INK = (30, 34, 62)


def canvas(w, h):
    return Image.new("L", (w * S, h * S), 0)


def shape(w, h, draw):
    m = canvas(w, h)
    draw(ImageDraw.Draw(m), S)
    return m


def grow(mask, px):
    """The mask made `px` pixels wider all round."""
    r = int(px * S)
    out = mask
    while r > 0:
        k = min(r, 5)
        out = out.filter(ImageFilter.MaxFilter(k * 2 + 1))
        r -= k
    return out.filter(ImageFilter.GaussianBlur(S * 0.35)).point(lambda v: 255 if v > 127 else 0)


def gradient(w, h, top, bottom):
    strip = Image.new("RGB", (1, h * S))
    for y in range(h * S):
        t = y / (h * S - 1)
        strip.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return strip.resize((w * S, h * S))


def paint(size, layers):
    """layers: [(mask, colour or (top, bottom), alpha)], back to front."""
    w, h = size
    out = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    for mask, colour, alpha in layers:
        fill = gradient(w, h, *colour) if isinstance(colour[0], tuple) else Image.new("RGB", out.size, colour)
        fill.putalpha(mask.point(lambda v: round(v * alpha)))
        out = Image.alpha_composite(out, fill)
    # premultiplied while it is made smaller, so the edge does not turn dark
    return out.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")


def lighter(c, k):
    return tuple(round(v + (255 - v) * k) for v in c)


def darker(c, k):
    return tuple(round(v * (1 - k)) for v in c)


def solid(size, draw, colour, shine=None, line=4, extra=()):
    """A shape with an outline, a soft gradient, a shadow at its lower edge and an optional shine."""
    w, h = size
    body = shape(w, h, draw)
    low = ImageChops.subtract(body, ImageChops.offset(body, 0, -int(h * S * 0.10)))
    low = ImageChops.darker(low, body)
    layers = [(grow(body, line), INK, 1), (body, (lighter(colour, 0.22), darker(colour, 0.10)), 1), (low, darker(colour, 0.45), 0.55)]
    if shine:
        layers.append((ImageChops.darker(shape(w, h, shine), body), (255, 255, 255), 0.45))
    for d, c, a in extra:
        layers.append((ImageChops.darker(shape(w, h, d), body), c, a))
    return paint(size, layers)


def rounded(x0, y0, x1, y1, r):
    return lambda d, s: d.rounded_rectangle([x0 * s, y0 * s, x1 * s, y1 * s], r * s, fill=255)


def oval(x0, y0, x1, y1):
    return lambda d, s: d.ellipse([x0 * s, y0 * s, x1 * s, y1 * s], fill=255)


def poly(*pts):
    return lambda d, s: d.polygon([(x * s, y * s) for x, y in pts], fill=255)


def many(*fs):
    def f(d, s):
        for one in fs:
            one(d, s)
    return f


def body(colour):
    return solid((148, 156), many(rounded(10, 10, 138, 134, 44), rounded(34, 110, 114, 148, 18)), colour, oval(24, 18, 62, 44), extra=[
        (many(oval(22, 112, 32, 122), oval(116, 112, 126, 122)), darker(colour, 0.5), 1),
    ])


def head(colour, crown=False):
    face = rounded(26, 34, 146, 102, 30)
    im = solid((172, 124), rounded(8, 8, 164, 116, 46), colour, oval(26, 12, 78, 30), extra=[
        (rounded(21, 29, 151, 107, 34), INK, 1), (face, (38, 48, 92), 1), (poly((36, 34), (70, 34), (44, 102), (26, 102), (26, 60)), (255, 255, 255), 0.07),
    ])
    if not crown:
        return im
    big = Image.new("RGBA", (172, 160), (0, 0, 0, 0))
    big.alpha_composite(solid((172, 60), poly((44, 52), (36, 10), (64, 30), (86, 6), (108, 30), (136, 10), (128, 52)), (255, 205, 74), poly((46, 46), (42, 24), (56, 36), (56, 46))), (0, 0))
    big.alpha_composite(im, (0, 36))
    return big


def eyes(kind):
    glow = (126, 240, 255)
    if kind == "open":
        fs = many(rounded(14, 6, 32, 42, 9), rounded(64, 6, 82, 42, 9))
    elif kind == "closed":
        fs = many(rounded(10, 22, 36, 29, 3), rounded(60, 22, 86, 29, 3))
    else:
        def fs(d, s):
            for x in (23, 73):
                d.arc([(x - 15) * s, 12 * s, (x + 15) * s, 44 * s], 190, 350, fill=255, width=7 * s)
    m = shape(96, 48, fs)
    halo = m.filter(ImageFilter.GaussianBlur(4 * S))
    return paint((96, 48), [(halo, glow, 0.55), (m, (lighter(glow, 0.7), glow), 1)])


def limb(w, h, colour):
    return solid((w, h), rounded(6, 6, w - 6, h - 6, (w - 12) / 2), colour, rounded(11, 12, 17, h * 0.6, 3), line=3.5)


def forearm(colour):
    return solid((48, 76), many(rounded(14, 5, 34, 48, 10), oval(7, 36, 41, 70)), colour, oval(13, 40, 24, 50), line=3.5, extra=[(rounded(8, 34, 40, 41, 3), darker(colour, 0.4), 0.9)])


def shin(colour):
    return solid((62, 74), many(rounded(14, 5, 34, 52, 10), rounded(10, 42, 56, 69, 13)), colour, rounded(16, 46, 34, 51, 2), line=3.5, extra=[(rounded(6, 62, 60, 72, 2), darker(colour, 0.5), 0.9)])


def antenna():
    stick = solid((36, 64), rounded(15, 22, 21, 62, 3), (150, 160, 190), line=3)
    ball = solid((36, 64), oval(6, 5, 30, 29), (255, 120, 92), oval(11, 8, 19, 16), line=3)
    stick.alpha_composite(ball)
    return stick


def scarf():
    colour = (255, 146, 64)
    stripes = many(*[poly((x, 0), (x + 10, 0), (x + 4, 60), (x - 6, 60)) for x in (46, 84, 122)])
    return solid((168, 52), poly((6, 8), (60, 5), (160, 10), (148, 25), (162, 42), (60, 47), (6, 42)), colour, extra=[(stripes, (255, 236, 200), 0.9)])


def collar():
    return solid((104, 34), rounded(6, 6, 98, 28, 11), (255, 146, 64), rounded(16, 9, 46, 13, 2))


def tank():
    return paint((84, 84), [(shape(84, 84, oval(2, 2, 82, 82)), (22, 26, 52), 1)])


def liquid():
    def wave(d, s):
        import math
        pts = [(x, 14 + 5 * math.sin(x / 120 * math.tau * 2)) for x in range(0, 121, 2)]
        d.polygon([(x * s, y * s) for x, y in pts + [(120, 100), (0, 100)]], fill=255)
    m = shape(120, 100, wave)
    top = ImageChops.subtract(m, ImageChops.offset(m, 0, 5 * S))
    return paint((120, 100), [(m, ((92, 226, 160), (26, 150, 150)), 1), (top, (214, 255, 226), 0.9)])


def bubble():
    return paint((22, 22), [(shape(22, 22, oval(1, 1, 21, 21)), (220, 255, 236), 0.85), (shape(22, 22, oval(4, 4, 18, 18)), (70, 200, 160), 0.9), (shape(22, 22, oval(5, 5, 10, 10)), (255, 255, 255), 0.9)])


def glass():
    ring = ImageChops.subtract(shape(96, 96, oval(2, 2, 94, 94)), shape(96, 96, oval(11, 11, 85, 85)))
    edge = ImageChops.subtract(shape(96, 96, oval(5, 5, 91, 91)), shape(96, 96, oval(9, 9, 87, 87)))
    shine = ImageChops.subtract(shape(96, 96, oval(17, 15, 79, 77)), shape(96, 96, oval(22, 22, 90, 90)))
    return paint((96, 96), [(ring, INK, 1), (edge, (196, 206, 230), 1), (shine, (255, 255, 255), 0.55)])


def sword():
    blade = solid((40, 136), poly((20, 5), (31, 22), (29, 92), (11, 92), (9, 22)), (206, 222, 244), poly((20, 8), (14, 22), (14, 90), (18, 90)), line=3.5)
    grip = solid((40, 136), many(rounded(5, 90, 35, 101, 5), rounded(15, 98, 25, 130, 4)), (232, 170, 60), line=3.5)
    blade.alpha_composite(grip)
    return blade


def wand():
    stick = solid((52, 120), rounded(22, 40, 30, 115, 4), (150, 96, 60), line=3.5)
    import math
    star = [(26 + r * math.sin(i * math.pi / 5), 26 - r * math.cos(i * math.pi / 5)) for i, r in ((i, 21 if i % 2 == 0 else 10) for i in range(10))]
    stick.alpha_composite(solid((52, 120), poly(*star), (255, 214, 84), oval(18, 14, 27, 23), line=3.5))
    return stick


def shadow():
    m = shape(180, 36, oval(10, 5, 170, 31)).filter(ImageFilter.GaussianBlur(3 * S))
    return paint((180, 36), [(m, (12, 14, 34), 0.5)])


BLUE, GOLD, DARK = (74, 142, 232), (246, 180, 56), (92, 78, 150)


def pictures():
    out = {
        "shadow": shadow(), "body": body(BLUE), "head": head(BLUE), "eyes": eyes("open"), "eyes_closed": eyes("closed"), "eyes_happy": eyes("happy"), "antenna": antenna(),
        "upper_arm": limb(34, 62, (176, 190, 220)), "forearm": forearm(BLUE), "thigh": limb(36, 62, (176, 190, 220)), "shin": shin(BLUE), "scarf": scarf(), "collar": collar(),
        "tank": tank(), "liquid": liquid(), "bubble": bubble(), "glass": glass(), "sword": sword(), "wand": wand(),
        "body_gold": body(GOLD), "head_gold": head(GOLD, crown=True), "forearm_gold": forearm(GOLD), "shin_gold": shin(GOLD),
        "body_night": body(DARK), "head_night": head(DARK), "forearm_night": forearm(DARK), "shin_night": shin(DARK),
    }
    return out
