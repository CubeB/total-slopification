"""Draws art/logo.png: the word that takes the place of ANNIHILATION in the main menu's title, in the title's own manner: tall end
letters with dark steel sides that run back towards the middle, and plated cream metal faces. All of it is drawn here; nothing is
taken from the game. Its places are those of the menu's picture of 640 by 480, from row TOP.

It also draws art/banner.png, the whole title TOTAL SLOPIFICATION on a dark ground, for the README.

    python tools/make_logo.py [FONT]      needs Pillow and numpy, and a heavy condensed font (Impact by default)
"""
import math, pathlib, random, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = sys.argv[1] if len(sys.argv) > 1 else "C:/Windows/Fonts/impact.ttf"
S = 6                                   # drawn this many times as large, then shrunk
W, H, TOP = 640, 190, 110               # the picture's size, and the row of the menu's picture where it starts
TEXT = "SLOPIFICATION"
FIRST, LAST = (76, 142), (516, 577)     # the end letters, left and right edge
END = (146, 275)                        # their top and foot
MIDDLE, BETWEEN = (182, 265), (147, 507)
GAP, I_WIDTH = 5, 17
OVER = ("TOTAL", (120, 158), ((187, 204), (250, 271), (316, 334), (379, 402), (448, 466)))       # the banner's small word
FLARE = (521, 150)                      # the top left corner of the last letter


def letter(ch, w, h):
    font = ImageFont.truetype(FONT, 500)
    box = font.getbbox(ch)
    m = Image.new("L", (box[2] - box[0], box[3] - box[1]))
    ImageDraw.Draw(m).text((-box[0], -box[1]), ch, 255, font=font)
    return m.resize((round(w * S), round(h * S)), Image.LANCZOS)


def faces(whole):
    """The masks of the end letters and of the others, with the small word over them if `whole`."""
    ends, middle = Image.new("L", (W * S, H * S)), Image.new("L", (W * S, H * S))

    def put(m, ch, x0, x1, rows):
        m.paste(letter(ch, x1 - x0, rows[1] - rows[0]), (round(x0 * S), round((rows[0] - TOP) * S)))

    put(ends, TEXT[0], *FIRST, END)
    put(ends, TEXT[-1], *LAST, END)
    inner = TEXT[1:-1]
    wide = (BETWEEN[1] - BETWEEN[0] - GAP * (len(inner) - 1) - I_WIDTH * inner.count("I")) / (len(inner) - inner.count("I"))
    x = BETWEEN[0]
    for ch in inner:
        w = I_WIDTH if ch == "I" else wide
        put(middle, ch, x, x + w, MIDDLE)
        x += w + GAP
    if whole:
        for ch, (x0, x1) in zip(OVER[0], OVER[2]):
            put(middle, ch, x0, x1, OVER[1])
    return ends, middle


def plates():
    """Metal plates of many sizes laid over each other, each a little brighter or darker, with a dark seam and a lit edge."""
    size = (W * S, H * S)
    im, seams = Image.new("L", size, 205), Image.new("L", size, 0)
    d, s = ImageDraw.Draw(im), ImageDraw.Draw(seams)
    for _ in range(420):
        x, y, w, h = random.randint(-10, W) * S, random.randint(-10, H) * S, random.randint(10, 44) * S, random.randint(9, 38) * S
        cut = random.choice([0, 0, 1, 2, 2]) * min(w, h) // 2
        cell = [(x, y), (x + w - cut, y), (x + w, y + cut), (x + w, y + h), (x, y + h)]
        d.polygon(cell, fill=random.randint(176, 226))
        s.polygon(cell, fill=0)
        s.line(cell + cell[:1], fill=random.choice([90, 170, 255]), width=S * 5 // 6)
    return np.asarray(im, float), np.asarray(seams.filter(ImageFilter.GaussianBlur(S / 6)), float) / 255


def with_flare(art, fx, fy):
    """Adds a lens flare at (fx, fy). It is light, so where the art is clear it is laid on as its own colour at its own strength."""
    h, w = art.shape[:2]
    y, x = np.mgrid[0:h, 0:w].astype(float)
    dx, dy = x - fx, y - fy
    d = np.hypot(dx, dy)
    glow = np.zeros((h, w, 3))

    def add(shape, colour):
        glow[...] += shape[..., None] * np.array(colour, float)

    add(np.exp(-(d / 6.5) ** 2) * 2.4, (255, 255, 255))                                      # the core
    add(np.exp(-d / 14) * 0.75, (150, 205, 255))
    add(np.exp(-d / 34) * 0.22, (90, 140, 255))
    add(np.exp(-(dy / 1.1) ** 2) * np.exp(-np.abs(dx) / 80) * 1.25, (150, 200, 255))          # the long streak
    add(np.exp(-(dy / 2.6) ** 2) * np.exp(-np.abs(dx) / 52) * 0.32, (70, 120, 255))
    for turn, reach, power in ((90, 20, 1.0), (45, 12, .55), (135, 12, .55)):                    # the star
        a = math.radians(turn)
        along, across = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
        add(np.exp(-(across / 0.75) ** 2) * np.exp(-np.abs(along) / reach) * power, (215, 232, 255))
    add(np.exp(-((d - 34) / 1.6) ** 2) * 0.16, (255, 150, 90))                               # the halo, red outside and blue inside
    add(np.exp(-((d - 31) / 1.6) ** 2) * 0.14, (90, 170, 255))
    a = art[..., 3:] / 255
    lit = art[..., :3] * a + glow                                                            # over black, premultiplied
    alpha = np.maximum(a, np.clip(glow.max(-1, keepdims=True) / 255, 0, 1))
    return np.dstack([lit / np.maximum(alpha, 1e-3), alpha * 255]).clip(0, 255)


def draw(whole):
    random.seed(11)
    ends, middle = faces(whole)
    size = ends.size
    m = ImageChops.lighter(ends, middle)
    f = np.asarray(m, float) / 255
    # the end letters' sides: their faces repeated ever smaller towards a point behind the middle
    sides = Image.new("L", size)
    cx, cy = size[0] / 2, (212 - TOP) * S
    for k in range(48, 0, -1):
        t = 1 - 0.085 * k / 48
        sides = ImageChops.lighter(sides, ends.transform(size, Image.AFFINE, (1 / t, 0, cx - cx / t, 0, 1 / t, cy - cy / t), Image.BILINEAR))
    side = np.asarray(sides, float) / 255
    base, seam = plates()
    rng = np.random.default_rng(7)

    def noise(w, h):
        return np.asarray(Image.fromarray((rng.random((h, w)) * 255).astype("uint8")).resize(size, Image.BICUBIC), float) - 128

    light = base + noise(W, H) * 0.10 + noise(W // 14, H // 14) * 0.2
    # each letter bright above its middle and darker at the foot
    rows = np.arange(size[1]) / S + TOP

    def shade(rows_of, top, foot):
        t = ((rows - rows_of[0]) / (rows_of[1] - rows_of[0])).clip(0, 1)
        return (top + (foot - top) * t ** 1.4)[:, None]

    e = np.asarray(ends, float) / 255
    light *= shade(END, 1.0, 0.68) * e + shade(MIDDLE, 1.12, 0.78) * (1 - e)
    light = light * (1 - 0.52 * seam) + 26 * np.roll(seam, (S, S), (0, 1))
    soft = np.asarray(m.filter(ImageFilter.GaussianBlur(S * 0.7)), float) / 255               # a bevel, lit from the top left
    gy, gx = np.gradient(soft)
    light = np.clip((light + (gx + gy) * 330 * S / 2 - 175) * 1.45 + 182, 24, 255)
    cream = light[..., None] / 255 * np.array([252, 249, 222])
    steel = np.array([24, 32, 54]) * (1.0 + noise(W, H)[..., None] * 0.0015)
    rgb = steel * (1 - f[..., None]) + cream * f[..., None]
    solid = np.maximum(f, side)
    small = Image.fromarray((solid * 255).astype("uint8")).resize((W * 2, H * 2), Image.BOX)
    shadow = small.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(4)).resize(size, Image.BILINEAR)
    alpha = np.maximum(solid, np.clip(np.asarray(shadow, float) / 255 * 1.45, 0, 0.97))
    rgb = rgb * solid[..., None]
    # shrunk with its colours weighted by how solid they are
    out = np.dstack([rgb * alpha[..., None], alpha * 255]).clip(0, 255)
    out = out.reshape(H, S, W, S, 4).mean((1, 3))
    out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
    out = with_flare(out, FLARE[0], FLARE[1] - TOP)
    return Image.fromarray(out.clip(0, 255).round().astype("uint8"), "RGBA")


def banner():
    """The whole title on a dark ground, brighter behind the letters."""
    title = draw(True)
    y, x = np.mgrid[0:H, 0:W].astype(float)
    light = np.exp(-((x - W / 2) / 300) ** 2 - ((y - 95) / 85) ** 2)[..., None]
    ground = np.array([9, 9, 12]) + light * np.array([26, 36, 54])
    im = Image.fromarray(ground.round().astype("uint8")).convert("RGBA")
    im.alpha_composite(title)
    return im.convert("RGB")


draw(False).save(ROOT / "art" / "logo.png")
banner().save(ROOT / "art" / "banner.png")
