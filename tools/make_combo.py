"""Draws the words and the digits of the combo counter (lua/76_combo.lua) in the metal of the title, in the way of make_logo.py, and
writes them to data/slop/. All of it is drawn here; nothing is taken from the game.

    python tools/make_combo.py [SHEET]     needs Pillow, numpy and Impact (or the font in $SLOP_FONT); SHEET is a PNG of all of them, to look at

A .pic file has colours of its own, which the script matches to the game's as a match starts. It is "SLOPPIC1", the width and height (16
bits each, little-endian), 63 colours of 3 bytes, the same in every file, and a byte for each pixel: 0 for a clear one, else 1 + 4 * the colour + the pixel's
place in a square of 2 by 2, by which the script dithers. The phrase's file goes on with the number of its words (a byte) and the column
where each begins (16 bits), as they come one by one.
"""
import os, pathlib, random, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "data" / "slop"
WORDS = ["DOUBLE KILL", "TRIPLE KILL", "MULTI SLOP", "MEGA SLOP", "ULTRA SLOP", "MONSTER SLOP"]      # the last is the title itself
FONT = os.environ.get("SLOP_FONT", "C:/Windows/Fonts/impact.ttf")
PHRASE = "OH BABY A TRIPLE!"            # what pops up under TRIPLE KILL: change it here, and run this
S = 6                                   # drawn this many times as large, then shrunk
PAD = 14                                # around the letters, for their shadow
END, INNER = (12, 96), (35, 90)         # rows of the tops and feet
HEIGHT = 110
GAP, SPACE = 4, 15
SIDE = 9                                # more room beside the end letters, for their sides
WIDE = {"I": 13, "M": 47, "N": 38, "O": 37}          # widths of the inner letters; the others have 34
END_WIDE = {"M": 62, "I": 20, "!": 22}                         # and of the end letters; the others have 43
DIGITS, DIGIT_WIDE, DIGIT_HEIGHT = "0123456789x", 40, 64
COLOURS = 63


def letter(ch, w, h):
    font = ImageFont.truetype(FONT, 500)
    box = font.getbbox(ch)
    m = Image.new("L", (box[2] - box[0], box[3] - box[1]))
    ImageDraw.Draw(m).text((-box[0], -box[1]), ch, 255, font=font)
    return m.resize((round(w * S), round(h * S)), Image.LANCZOS)


def plates(w, h):
    """Metal plates of many sizes laid over each other, each a little brighter or darker, with a dark seam and a lit edge."""
    size = (w * S, h * S)
    im, seams = Image.new("L", size, 205), Image.new("L", size, 0)
    d, s = ImageDraw.Draw(im), ImageDraw.Draw(seams)
    for _ in range(w * h // 290):
        x, y, pw, ph = random.randint(-10, w) * S, random.randint(-10, h) * S, random.randint(10, 44) * S, random.randint(9, 38) * S
        cut = random.choice([0, 0, 1, 2, 2]) * min(pw, ph) // 2
        cell = [(x, y), (x + pw - cut, y), (x + pw, y + cut), (x + pw, y + ph), (x, y + ph)]
        d.polygon(cell, fill=random.randint(176, 226))
        s.polygon(cell, fill=0)
        s.line(cell + cell[:1], fill=random.choice([90, 170, 255]), width=S * 5 // 6)
    return np.asarray(im, float), np.asarray(seams.filter(ImageFilter.GaussianBlur(S / 6)), float) / 255


def metal(ends, middle, w, h, end, inner, back):
    """The letters of the two masks in metal, w by h pixels: `end` and `inner` are the rows of their tops and feet, and `back` the row
    of the point that the sides run to."""
    random.seed(11)
    size = ends.size
    m = ImageChops.lighter(ends, middle)
    f = np.asarray(m, float) / 255
    # the end letters' sides: their faces repeated ever smaller towards a point behind the middle
    sides = Image.new("L", size)
    cx, cy = size[0] / 2, back * S
    for k in range(48, 0, -1):
        t = 1 - 0.085 * k / 48
        sides = ImageChops.lighter(sides, ends.transform(size, Image.AFFINE, (1 / t, 0, cx - cx / t, 0, 1 / t, cy - cy / t), Image.BILINEAR))
    side = np.asarray(sides, float) / 255
    base, seam = plates(w, h)
    rng = np.random.default_rng(7)

    def noise(nw, nh):
        return np.asarray(Image.fromarray((rng.random((nh, nw)) * 255).astype("uint8")).resize(size, Image.BICUBIC), float) - 128

    light = base + noise(w, h) * 0.10 + noise(w // 14, h // 14) * 0.2
    # each letter bright above its middle and darker at the foot
    rows = np.arange(size[1]) / S

    def shade(rows_of, top, foot):
        t = ((rows - rows_of[0]) / (rows_of[1] - rows_of[0])).clip(0, 1)
        return (top + (foot - top) * t ** 1.4)[:, None]

    e = np.asarray(ends, float) / 255
    light *= shade(end, 1.0, 0.68) * e + shade(inner, 1.12, 0.78) * (1 - e)
    light = light * (1 - 0.52 * seam) + 26 * np.roll(seam, (S, S), (0, 1))
    soft = np.asarray(m.filter(ImageFilter.GaussianBlur(S * 0.7)), float) / 255               # a bevel, lit from the top left
    gy, gx = np.gradient(soft)
    light = np.clip((light + (gx + gy) * 330 * S / 2 - 175) * 1.45 + 182, 24, 255)
    cream = light[..., None] / 255 * np.array([252, 249, 222])
    steel = np.array([24, 32, 54]) * (1.0 + noise(w, h)[..., None] * 0.0015)
    rgb = steel * (1 - f[..., None]) + cream * f[..., None]
    solid = np.maximum(f, side)
    small = Image.fromarray((solid * 255).astype("uint8")).resize((w * 2, h * 2), Image.BOX)
    shadow = small.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(4)).resize(size, Image.BILINEAR)
    alpha = np.maximum(solid, np.clip(np.asarray(shadow, float) / 255 * 1.45, 0, 0.97))
    rgb = rgb * solid[..., None]
    # shrunk with its colours weighted by how solid they are
    out = np.dstack([rgb * alpha[..., None], alpha * 255]).clip(0, 255)
    out = out.reshape(h, S, w, S, 4).mean((1, 3))
    out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
    return out


def word(text, k=1.0):
    """The picture of a phrase, `k` times as large: its first and last letter tall, with sides."""
    def by(n):
        return round(n * k)

    end, inner, side, high = tuple(map(by, END)), tuple(map(by, INNER)), by(SIDE), by(HEIGHT)
    widths = [by(END_WIDE.get(c, 43) if i in (0, len(text) - 1) else SPACE if c == " " else WIDE.get(c, 34)) for i, c in enumerate(text)]
    w = sum(widths) + by(GAP) * (len(text) - 1) + 2 * side + 2 * PAD
    w += -w % 8                         # the script scales by eighths
    size = (w * S, high * S)
    ends, middle = Image.new("L", size), Image.new("L", size)
    x, starts = PAD, [0]
    for i, (ch, wide) in enumerate(zip(text, widths)):
        if ch == " ":
            starts.append(x + wide // 2)
        else:
            last = i in (0, len(text) - 1)
            rows = end if last else inner
            (ends if last else middle).paste(letter(ch, wide, rows[1] - rows[0]), (x * S, rows[0] * S))
        x += wide + by(GAP) + (side if i in (0, len(text) - 2) else 0)
    return metal(ends, middle, w, high, end, inner, by(56)), starts


def title():
    """TOTAL SLOPIFICATION as in the menu: the places of make_logo.py, a little closer in."""
    w, h, left, top = 528, 180, 60, 110
    ends, middle = Image.new("L", (w * S, h * S)), Image.new("L", (w * S, h * S))

    def put(m, ch, x0, x1, rows):
        m.paste(letter(ch, x1 - x0, rows[1] - rows[0]), (round((x0 - left) * S), round((rows[0] - top) * S)))

    put(ends, "S", 76, 142, (146, 275))
    put(ends, "N", 516, 577, (146, 275))
    inner, x = "LOPIFICATIO", 147
    wide = (360 - 5 * (len(inner) - 1) - 17 * 3) / (len(inner) - 3)
    for ch in inner:
        put(middle, ch, x, x + (17 if ch == "I" else wide), (182, 265))
        x += (17 if ch == "I" else wide) + 5
    for ch, x0, x1 in zip("TOTAL", (187, 250, 316, 379, 448), (204, 271, 334, 402, 466)):
        put(middle, ch, x0, x1, (120, 158))
    return metal(ends, middle, w, h, (146 - top, 275 - top), (182 - top, 265 - top), 212 - top)[:176]


def digits():
    """The digits and the x side by side, each in a cell of its own."""
    parts = []
    for ch in DIGITS:
        size = (DIGIT_WIDE * S, DIGIT_HEIGHT * S)
        ends, m = Image.new("L", size), Image.new("L", size)
        rows = (24, 56) if ch == "x" else (8, 56)
        wide = 18 if ch == "1" else 26
        m.paste(letter("X" if ch == "x" else ch, wide, rows[1] - rows[0]), ((DIGIT_WIDE - wide) // 2 * S, rows[0] * S))
        parts.append(metal(ends, m, DIGIT_WIDE, DIGIT_HEIGHT, (8, 56), (8, 56), 32))
    return np.concatenate(parts, 1)


def solid(art):
    """Where a picture isn't clear: its letters whole, and its shadow as a black pattern that thins out."""
    h, w = art.shape[:2]
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 + 1 / 32
    return art[..., 3] / 255 > np.tile(bayer, (h // 4 + 1, w // 4 + 1))[:h, :w] * 0.8 + 0.1


def common(arts):
    """The colours of all the pictures together."""
    row = np.concatenate([a[..., :3][solid(a)] for a in arts]).clip(0, 255).round().astype("uint8").reshape(1, -1, 3)
    few = Image.fromarray(row, "RGB").quantize(COLOURS, Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    return np.array((few.getpalette() + [0] * 768)[:COLOURS * 3], "uint8").reshape(-1, 3)


def packed(art, palette):
    """A .pic file of an RGBA picture, and what it looks like."""
    h, w = art.shape[:2]
    whole = solid(art)
    nearest = ((art[:, :, None, :3].clip(0, 255) - palette.astype(float)) ** 2).sum(-1).argmin(-1)
    y, x = np.mgrid[0:h, 0:w]
    pixels = np.where(whole, 1 + 4 * nearest + (y % 2 * 2 + x % 2), 0).astype("uint8")
    data = b"SLOPPIC1" + bytes([w & 255, w >> 8, h & 255, h >> 8]) + palette.tobytes() + pixels.tobytes()
    seen = np.where(whole[..., None], palette[nearest], [92, 98, 70]).astype("uint8")
    return data, Image.fromarray(seen, "RGB")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    pictures = [(f"combo_{i}", word(text)[0]) for i, text in enumerate(WORDS, 1)]
    pictures += [(f"combo_{len(WORDS) + 1}", title()), ("combo_digits", digits())]
    palette = common([art for _, art in pictures])
    phrase, starts = word(PHRASE, 0.6)
    pictures.append(("combo_triple", phrase))
    shown = []
    for name, art in pictures:
        data, seen = packed(art, palette)
        if name == "combo_triple":
            data += bytes([len(starts)]) + b"".join(x.to_bytes(2, "little") for x in starts)
        (OUT / f"{name}.pic").write_bytes(data)
        shown.append(seen)
        print(f"{name}.pic", *seen.size, len(data))
    if len(sys.argv) > 1:
        sheet = Image.new("RGB", (max(i.width for i in shown), sum(i.height for i in shown)), (92, 98, 70))
        y = 0
        for i in shown:
            sheet.paste(i, (0, y))
            y += i.height
        sheet.save(sys.argv[1])


if __name__ == "__main__":
    main()
