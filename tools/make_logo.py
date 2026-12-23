"""Draws art/logo.png, the menu's lettering, in the manner of the game's title: tall end letters, plated cream metal
faces and dark steel sides that run back towards the middle. All of it is drawn here; nothing is taken from the game.

    python tools/make_logo.py [FONT]      needs Pillow and numpy, and a heavy condensed font (Impact by default)
"""
import math, pathlib, random, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = sys.argv[1] if len(sys.argv) > 1 else "C:/Windows/Fonts/impact.ttf"
S = 8                                   # drawn this many times as large, then shrunk
W, H = 484, 74                          # the letters' part of the picture
MARGIN = (62, 30)                       # room around it, left and right, above and below, for the flare
FLARE = (446, 11)                       # where the flare sits: the top left corner of the last letter
TEXT = "TOTAL SLOPIFICATION"
END, MIDDLE = 58, 40                    # the letters' heights at the ends and in the middle
BASE = 66                               # the row the end letters stand on
GAP = 1
random.seed(7)


def letter(ch, w, h):
    font = ImageFont.truetype(FONT, 400)
    box = font.getbbox(ch)
    m = Image.new("L", (box[2] - box[0], box[3] - box[1]))
    ImageDraw.Draw(m).text((-box[0], -box[1]), ch, 255, font=font)
    return m.resize((int(w * S), int(h * S)), Image.LANCZOS)


def face():
    """The letters' faces as a mask."""
    n = len(TEXT)
    heights = [END if i in (0, n - 1) else MIDDLE for i in range(n)]
    narrow = {" ": 0.35, "I": 0.5, "M": 1.3}
    widths = [h * 0.87 * narrow.get(TEXT[i], 1) for i, h in enumerate(heights)]
    scale = (W - 14 - GAP * (n - 1)) / sum(widths)
    m = Image.new("L", (W * S, H * S))
    x = 7.0
    for i, ch in enumerate(TEXT):
        w, h = widths[i] * scale, heights[i]
        top = BASE - h if i in (0, n - 1) else BASE - 5 - h
        if ch != " ":
            m.paste(letter(ch, w, h), (int(x * S), int(top * S)))
        x += w + GAP
    return m


def plates():
    """Metal plates: cells of slightly different brightness with a dark seam and a light edge between them."""
    w, h = W * S, H * S
    im = Image.new("L", (w, h), 200)
    d = ImageDraw.Draw(im)
    seams = Image.new("L", (w, h), 0)
    s = ImageDraw.Draw(seams)
    x = 0
    while x < w:
        cw, y = random.randint(9, 20) * S, 0
        while y < h:
            ch, lean = random.randint(8, 22) * S, random.choice([-6, 0, 0, 0, 6]) * S
            cell = [(x, y), (x + cw, y + lean), (x + cw, y + ch + lean), (x, y + ch)]
            d.polygon(cell, fill=random.randint(200, 246))
            s.line(cell + cell[:1], fill=255, width=S * 3 // 4)
            if random.random() < 0.4:
                s.line([cell[0], cell[2]], fill=170, width=S // 2)
            y += ch
        x += cw
    return np.asarray(im, float), np.asarray(seams.filter(ImageFilter.GaussianBlur(S / 5)), float) / 255


def with_flare(art, fx, fy):
    """Adds a lens flare at (fx, fy). It is light, so where the art is clear it is laid on as its own colour at its own strength."""
    h, w = art.shape[:2]
    y, x = np.mgrid[0:h, 0:w].astype(float)
    dx, dy = x - fx, y - fy
    d = np.hypot(dx, dy)
    glow = np.zeros((h, w, 3))

    def add(shape, colour):
        glow[...] += shape[..., None] * np.array(colour, float)

    add(np.exp(-(d / 4.2) ** 2) * 2.4, (255, 255, 255))                                      # the core
    add(np.exp(-d / 9) * 0.75, (150, 205, 255))
    add(np.exp(-d / 22) * 0.22, (90, 140, 255))
    add(np.exp(-(dy / 0.9) ** 2) * np.exp(-np.abs(dx) / 44) * 1.25, (150, 200, 255))          # the long streak
    add(np.exp(-(dy / 2.6) ** 2) * np.exp(-np.abs(dx) / 30) * 0.32, (70, 120, 255))
    for turn, reach, power in ((90, 11, 1.0), (45, 7, .55), (135, 7, .55)):                    # the star
        a = math.radians(turn)
        along, across = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
        add(np.exp(-(across / 0.75) ** 2) * np.exp(-np.abs(along) / reach) * power, (215, 232, 255))
    add(np.exp(-((d - 21) / 1.3) ** 2) * 0.16, (255, 150, 90))                               # the halo, red outside and blue inside
    add(np.exp(-((d - 19) / 1.3) ** 2) * 0.14, (90, 170, 255))
    cx, cy = w / 2, h / 2 + 6                                                                # ghosts, through the middle
    for t, radius, power, colour in ((.55, 5, .30, (90, 255, 170)), (.9, 3, .34, (255, 190, 90)), (1.35, 8, .20, (120, 140, 255))):
        gx, gy = fx + (cx - fx) * t, fy + (cy - fy) * t
        add(np.clip(radius + .7 - np.hypot(x - gx, y - gy), 0, 1) * power, colour)
    a = art[..., 3:] / 255
    lit = art[..., :3] * a + glow                                                            # over black, premultiplied
    alpha = np.maximum(a, np.clip(glow.max(-1, keepdims=True) / 255, 0, 1))
    return np.dstack([lit / np.maximum(alpha, 1e-3), alpha * 255]).clip(0, 255)


def main():
    m = face()
    f = np.asarray(m, float) / 255
    size = m.size
    # the sides: the faces repeated ever smaller towards a point behind the middle
    sides = Image.new("L", size)
    for k in range(24, 0, -1):
        t = 1 - 0.085 * k / 24
        cx, cy = size[0] / 2, size[1] * 0.62
        sides = ImageChops.lighter(sides, m.transform(size, Image.AFFINE, (1 / t, 0, cx - cx / t, 0, 1 / t, cy - cy / t), Image.BILINEAR))
    side = np.asarray(sides, float) / 255
    base, seam = plates()
    rng = np.random.default_rng(7)
    grain = Image.fromarray((rng.random((H * 2, W * 2)) * 255).astype("uint8")).resize(size, Image.BICUBIC)
    light = base + (np.asarray(grain, float) - 128) * 0.16
    light *= np.linspace(1.12, 0.70, size[1])[:, None]
    light = light * (1 - 0.5 * seam) + 22 * np.roll(seam, (S // 2, S // 2), (0, 1))
    # a bevel: lit from the top left
    soft = np.asarray(m.filter(ImageFilter.GaussianBlur(S * 0.8)), float) / 255
    gy, gx = np.gradient(soft)
    light = light + (gx + gy) * 520 * S / 2
    # hard contrast, as the title has: near white where it is lit, dark at the foot and in the seams
    light = np.clip((light - 175) * 1.7 + 172, 22, 255)
    cream = light[..., None] / 255 * np.array([255, 251, 222])
    steel_row = np.linspace(0.55, 1.0, size[1])[:, None, None]
    steel = steel_row * np.array([30, 44, 78]) + (np.asarray(grain, float)[..., None] - 128) * 0.12
    rgb = steel * (1 - f[..., None]) + cream * f[..., None]
    solid = np.maximum(f, side)
    shadow = np.asarray(Image.fromarray((solid * 255).astype("uint8")).filter(ImageFilter.MaxFilter(2 * S + 1)).filter(ImageFilter.GaussianBlur(S * 1.8)), float) / 255
    alpha = np.maximum(solid, np.clip(shadow * 1.5, 0, 0.97))
    rgb = rgb * solid[..., None]
    # shrunk with its colours weighted by how solid they are
    out = np.dstack([rgb * alpha[..., None], alpha * 255]).clip(0, 255)
    out = out.reshape(H, S, W, S, 4).mean((1, 3))
    out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
    mx, my = MARGIN
    out = np.pad(out, ((my, my), (mx, mx), (0, 0)))
    out = with_flare(out, FLARE[0] + mx, FLARE[1] + my)
    Image.fromarray(out.clip(0, 255).round().astype("uint8"), "RGBA").save(ROOT / "art" / "logo.png")


main()
