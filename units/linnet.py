"""Builds Linnet, Total Slopification's own light bot, for the light infantry slot (armpw).

    uv run --no-project units/linnet.py

Writes armpw.3do and slop_linnet.gaf to dist/linnet. It reads no game file: the shape and textures are our
own. PIECES holds the slot's contract, the names and pivots that the unit's script needs. See units/STYLE.md for the rules.

A unit faces -z, y is up. A face shows on the side its corners turn counter-clockwise on. Textures need four corners.
"""
import math, pathlib, struct

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "dist/linnet"
ONE = 65536
TOP = 26.389  # the slot's height
LIGHT = (-0.28, 0.88, -0.38)
# first palette index, and how many indices each of the five light steps moves down the ramp
MATERIALS = {"bone": (65, 1.6), "steel": (85, 1.5), "dark": (90, 0.9), "amber": (195, 1.6), "glass": (129, 1.7)}
TEAM = "32xlogos"  # the game's team colour entry, found by name when the game runs

# name, parent, pivot
PIECES = [("ground", None, (0, 0, 0)), ("pelvis", "ground", (0, 14.31, 4.52)),
          ("rthigh", "pelvis", (-1.62, -2.16, -4.52)), ("rleg", "rthigh", (-2.43, -2.83, 0)), ("rfoot", "rleg", (0, -6.07, 0)),
          ("lthigh", "pelvis", (1.62, -2.16, -4.52)), ("lleg", "lthigh", (2.43, -2.83, 0)), ("lfoot", "lleg", (0, -6.07, 0)),
          ("torso", "pelvis", (0, -0.54, -4.52)),
          ("luparm", "torso", (4.45, 6.07, 0.81)), ("lloarm", "luparm", (4.05, -3.46, 0.89)), ("lfire", "lloarm", (-0.11, 3.8, -14.92)),
          ("ruparm", "torso", (-4.45, 6.07, 0.81)), ("rloarm", "ruparm", (-4.05, -3.46, 0.89)), ("rfire", "rloarm", (-0.1, 3.8, -14.92))]


def newell(p):
    n = [0.0, 0.0, 0.0]
    for a, b in zip(p, p[1:] + p[:1]):
        n[0] += (a[1] - b[1]) * (a[2] + b[2])
        n[1] += (a[2] - b[2]) * (a[0] + b[0])
        n[2] += (a[0] - b[0]) * (a[1] + b[1])
    return n


class Shape:
    def __init__(self):
        self.faces = []  # (corner points, paint)

    def face(self, pts, mat, inside):
        n = newell(pts)
        size = math.hypot(*n)
        if size < 1e-6:
            return
        mid = [sum(c) / len(pts) for c in zip(*pts)]
        if sum(a * (m - i) for a, m, i in zip(n, mid, inside)) < 0:
            pts, n = pts[::-1], [-c for c in n]
        lit = sum(a * b for a, b in zip(n, LIGHT)) / size
        step = 0 if lit > 0.72 else 1 if lit > 0.35 else 2 if lit > -0.05 else 3 if lit > -0.5 else 4
        if len(pts) == 4:
            # the texture's bright edge goes on the face's highest edge
            k = max(range(4), key=lambda i: (round(pts[i][1] + pts[(i + 1) % 4][1], 3), -round(pts[i][2] + pts[(i + 1) % 4][2], 3)))
            pts = pts[k:] + pts[:k]
        area = size / 2
        if mat == TEAM:
            paint = TEAM if len(pts) == 4 else flat("dark", 2)
        elif len(pts) != 4 or area < 2.5:  # too small for a texture: it would only shimmer
            paint = flat(mat, step)
        else:
            paint = f"ns_{mat}_{'l' if area > 16 else 's'}{step}"
        self.faces.append((pts, paint))

    def loft(self, rings, mat, caps=(True, True), mats=None):
        """Skins a row of rings, each with the same number of points. mats: {side number: material}."""
        inside = [sum(p[i] for r in rings for p in r) / sum(len(r) for r in rings) for i in range(3)]
        n = len(rings[0])
        for a, b in zip(rings, rings[1:]):
            local = [sum(p[i] for p in a + b) / (2 * n) for i in range(3)]
            for s in range(n):
                t = (s + 1) % n
                self.face([a[s], a[t], b[t], b[s]], (mats or {}).get(s, mat), local)
        for on, ring in zip(caps, (rings[0], rings[-1])):
            if on:
                self.face(list(ring), mat, inside)
        return self

    def slab(self, c, h, mat, axis=2, cut=0.3, end=None, mats=None):
        """A box with its long edges chamfered, and its ends drawn in."""
        u, v = [i for i in range(3) if i != axis]
        cut = min(cut, h[u] * 0.8, h[v] * 0.8)
        end = cut if end is None else end
        rings = []
        for at, inset in ((-h[axis], end), (-h[axis] + end, 0), (h[axis] - end, 0), (h[axis], end)):
            a, b = max(h[u] - inset, 0.1), max(h[v] - inset, 0.1)
            k = min(cut, a * 0.8, b * 0.8)
            ring = []
            for x, y in ((-a + k, -b), (a - k, -b), (a, -b + k), (a, b - k), (a - k, b), (-a + k, b), (-a, b - k), (-a, -b + k)):
                p = [0.0] * 3
                p[u], p[v], p[axis] = c[u] + x, c[v] + y, c[axis] + at
                ring.append(tuple(p))
            rings.append(ring)
        return self.loft(rings, mat, mats=mats)

    def rod(self, a, b, ra, rb, mat, sides=6, caps=(True, True)):
        d = [q - p for p, q in zip(a, b)]
        L = math.hypot(*d)
        d = [x / L for x in d]
        ref = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
        s = [d[1] * ref[2] - d[2] * ref[1], d[2] * ref[0] - d[0] * ref[2], d[0] * ref[1] - d[1] * ref[0]]
        m = math.hypot(*s)
        s = [x / m for x in s]
        t = [d[1] * s[2] - d[2] * s[1], d[2] * s[0] - d[0] * s[2], d[0] * s[1] - d[1] * s[0]]
        ring = lambda o, r: [tuple(o[i] + r * (math.cos(g) * s[i] + math.sin(g) * t[i]) for i in range(3))
                             for g in (2 * math.pi * (k + 0.5) / sides for k in range(sides))]
        return self.loft([ring(a, ra), ring(b, rb)], mat, caps)


def flat(mat, step):
    first, by = MATERIALS[mat]
    return round(first + step * by)


def hull_ring(z, half, low, waist, high):
    """A six-sided section: narrow keel, wide waist, narrow back."""
    return [(-half * 0.35, low, z), (half * 0.35, low, z), (half, waist, z), (half * 0.42, high, z), (-half * 0.42, high, z), (-half, waist, z)]


def torso():
    s = Shape()
    s.rod((0, -1.6, 0), (0, 0.6, 0), 2.6, 3.4, "dark", 8)  # waist ring
    # the shell: a long keel that leans forward, team colour along its back
    s.loft([hull_ring(-8.2, 2.4, 2.6, 4.2, 5.6), hull_ring(-5.6, 4.6, 0.8, 4.6, 8.3), hull_ring(-1.0, 5.7, -0.2, 5.6, 10.3),
            hull_ring(3.4, 5.2, 0.4, 5.9, 9.9), hull_ring(6.0, 3.6, 2.4, 5.8, 8.2)], "bone", mats={3: TEAM, 0: "dark"})
    s.slab((0, 5.5, -6.9), (3.4, 0.8, 1.5), "dark", axis=0, cut=0.3)  # brow over the eye slit
    s.slab((0, 5.6, -8.1), (2.7, 0.6, 0.5), "glass", axis=0, cut=0.15)
    s.rod((-4.6, 6.07, 0.81), (4.6, 6.07, 0.81), 1.9, 1.9, "steel", 8)  # the arms' axle
    # cooling fins and two raked tail plates
    for y in (3.6, 5.2, 6.8):
        s.slab((0, y, 6.6), (3.0, 0.5, 1.3), "dark", axis=0, cut=0.15)
    for k in (-1, 1):
        s.loft([[(k * x, y, z) for x, y, z in r] for r in
                ([(1.8, 7.8, 1.6), (3.0, 7.8, 1.6), (3.0, 7.4, 6.4), (1.8, 7.4, 6.4)],
                 [(2.6, 11.4, 5.2), (3.5, 11.4, 5.2), (3.5, 11.2, 8.2), (2.6, 11.2, 8.2)])], "bone")
        s.slab((k * 3.05, 11.5, 6.7), (0.6, 0.4, 1.5), "amber", cut=0.1)
    # one sensor stalk, off centre, up to the slot's height
    s.rod((-1.2, 9.2, 0.6), (-1.2, 11.4, 0.6), 0.55, 0.4, "steel", 4)
    top = TOP - 13.77
    s.slab((-1.2, top - 0.75, 0.2), (0.95, 0.75, 1.2), "steel", cut=0.25)
    s.slab((-1.2, top - 0.75, -1.05), (0.55, 0.4, 0.2), "glass", cut=0.1)
    return s


def pelvis():
    # its pivot is behind the hips, so the shape sits forward of it
    s = Shape()
    s.slab((0, -1.9, -4.5), (2.2, 1.3, 2.0), "dark", axis=0, cut=0.5)
    s.rod((-3.0, -2.16, -4.52), (3.0, -2.16, -4.52), 1.1, 1.1, "steel", 6)
    return s


def thigh(k):
    s = Shape()
    s.rod((k * 0.6, 0, 0), (k * 2.9, 0, 0), 1.7, 1.5, "steel", 8)
    ring = lambda o, w, d: [(o[0] - w, o[1], o[2] - d), (o[0] + w, o[1], o[2] - d), (o[0] + w, o[1], o[2] + d), (o[0] - w, o[1], o[2] + d)]
    s.loft([ring((k * 2.0, 1.1, 0.4), 1.0, 1.9), ring((k * 2.4, -1.2, -0.6), 1.3, 2.1), ring((k * 2.43, -3.4, -1.2), 1.0, 1.4)], "bone")
    return s


def leg(k):
    s = Shape()
    s.rod((-1.7, 0, -0.6), (1.7, 0, -0.6), 1.35, 1.35, "steel", 8)  # knee
    ring = lambda y, z, w, d: [(-w, y, z - d), (w, y, z - d), (w, y, z + d), (-w, y, z + d)]
    # the shin sweeps back to a hock, then comes forward to the ankle
    s.loft([ring(0.4, -1.3, 1.25, 0.9), ring(-2.2, 0.5, 1.45, 1.3), ring(-3.9, 1.5, 1.1, 1.0)], "bone")
    s.loft([ring(-3.5, 1.5, 0.8, 0.9), ring(-6.2, 0.0, 0.7, 0.8)], "steel")
    s.rod((0, -0.6, 1.0), (0, -4.0, 3.0), 0.5, 0.5, "dark", 4)
    s.slab((0, -3.9, 2.4), (0.8, 0.6, 0.7), "amber", cut=0.2)
    return s


def foot(k):
    s = Shape()
    s.rod((-1.2, 0, 0), (1.2, 0, 0), 1.0, 1.0, "steel", 6)
    toe = lambda x, z, w, h: [(x - w, -3.2, z), (x + w, -3.2, z), (x + w * 0.6, -3.2 + h, z), (x - w * 0.6, -3.2 + h, z)]
    s.slab((0, -1.6, 0.1), (1.3, 1.2, 1.3), "dark", axis=1, cut=0.4)
    for x in (-1.5, 1.5):  # two splayed toes and a heel
        s.loft([toe(x * 0.5, 0.9, 1.0, 1.9), toe(x * 0.8, -2.4, 1.0, 1.7), toe(x * 1.15, -5.2, 0.6, 0.7)], "bone")
    s.loft([toe(0, 0.6, 0.9, 1.7), toe(0, 3.4, 0.6, 0.7)], "steel")
    return s


def shoulder(k):
    s = Shape()
    s.rod((k * 0.2, 0, 0), (k * 2.6, 0, 0), 2.0, 2.0, "dark", 8)
    # a raked shoulder blade, not a ball: it slopes down and out
    sec = lambda x, y, t, d: [(k * x, y, -d), (k * x, y + t, -d * 0.7), (k * x, y + t, d * 0.8), (k * x, y, d)]
    s.loft([sec(1.2, 1.4, 1.1, 2.6), sec(4.4, 0.6, 1.2, 3.2), sec(6.6, -1.4, 0.7, 2.2)], "bone", mats={1: TEAM})
    s.rod((k * 3.4, 0.4, 0.4), (k * 4.05, -3.2, 0.7), 1.0, 0.9, "steel", 6)
    return s


def forearm(k):
    """A three-sided gun pod with one barrel. The muzzle is where the script fires from: y 3.8, z -14.9."""
    s = Shape()
    tri = lambda z, w, lo, hi: [(-w * 0.3, lo, z), (w * 0.3, lo, z), (w, hi - 0.9, z), (w * 0.7, hi, z), (-w * 0.7, hi, z), (-w, hi - 0.9, z)]
    s.loft([tri(3.0, 1.7, 2.0, 5.4), tri(0.8, 2.6, 0.2, 6.2), tri(-5.4, 2.5, 0.6, 6.1), tri(-8.4, 1.8, 2.0, 5.5)], "bone")
    s.rod((0, 0.9, 0.0), (0, -1.0, -0.4), 1.1, 0.8, "steel", 6)
    s.slab((k * 2.4, 3.9, -2.4), (0.35, 0.7, 1.9), "amber", cut=0.15)
    s.rod((0, 3.8, -7.0), (0, 3.8, -12.2), 1.3, 1.2, "dark", 6)
    s.rod((0, 3.8, -11.4), (0, 3.8, -14.7), 1.75, 1.6, "steel", 6)
    s.rod((0, 3.8, -14.65), (0, 3.8, -14.75), 0.9, 0.9, "dark", 6)
    return s


def flare(k):
    # the script shows this only while it fires: a flat four-pointed star and a core
    s = Shape()
    for a, r in ((0, 1.9), (90, 1.9), (45, 1.2), (135, 1.2)):
        x, y = r * math.cos(math.radians(a)), r * math.sin(math.radians(a))
        for flip in (1, -1):
            pts = [(-x, -y, -1.5), (0, 0, 0.0), (x, y, -1.5), (0, 0, -8.5)][::flip]
            s.faces.append((pts, 208 if r > 1.5 else 192))
    return s


def ground():
    s = Shape()
    s.faces.append(([(16, 0, 16), (-16, 0, 16), (-16, 0, -16), (16, 0, -16)], 0))
    return s


def build():
    made = {"ground": ground(), "pelvis": pelvis(), "torso": torso()}
    for side, k in (("l", 1), ("r", -1)):
        for part, fn in (("thigh", thigh), ("leg", leg), ("foot", foot), ("uparm", shoulder), ("loarm", forearm), ("fire", flare)):
            made[side + part] = fn(k)
    return made


def write_3do(made):
    out = bytearray(52 * len(PIECES))
    text = {}

    def put(blob):
        out.extend(bytes(-len(out) % 4))
        at = len(out)
        out.extend(blob)
        return at

    def name(t):
        if t not in text:
            text[t] = put(t.encode() + b"\0")
        return text[t]

    order = [p[0] for p in PIECES]
    for i, (piece, parent, pivot) in enumerate(PIECES):
        points, prims = {}, []
        for pts, paint in made[piece].faces:
            idx = [points.setdefault(tuple(round(c * ONE) for c in p), len(points)) for p in pts]
            at = put(struct.pack(f"<{len(idx)}H", *idx))
            tex = isinstance(paint, str)
            prims.append(struct.pack("<8i", 0 if tex else paint, len(idx), 0, at, name(paint) if tex else 0, 0, 0, 0 if tex else 1))
        verts = put(b"".join(struct.pack("<3i", *p) for p in points))
        faces = put(b"".join(prims))
        sibling = next((j for j in range(i + 1, len(PIECES)) if PIECES[j][1] == parent), 0)
        child = next((j for j in range(len(PIECES)) if PIECES[j][1] == piece), 0)
        struct.pack_into("<13i", out, 52 * i, 1, len(points), len(prims), 0 if piece == "ground" else -1,
                         *(round(c * ONE) for c in pivot), name(piece), 0, verts, faces, 52 * sibling, 52 * child)
    return bytes(out)


def texture(mat, step, size):
    """A worn plate: bright top edge, dark bottom edge, and on large plates one seam, rivets and a little grime."""
    first, by = MATERIALS[mat]
    base = first + step * by
    seed = first * 31 + step * 7 + size
    rows = []
    for y in range(size):
        for x in range(size):
            v = base + 1.2 * (y / (size - 1) - 0.4)
            if size == 32:
                if (x * 73 ^ y * 151 ^ seed * 37) % 11 == 0:
                    v += 0.8
                if y == 21 or (x == 20 and y > 21):
                    v += 2.5
                if y == 22:
                    v -= 0.8
                if (x, y) in ((4, 5), (27, 5), (4, 27), (27, 27)):
                    v += 2.5
            edge = max(1, size // 16)
            if y < edge:
                v -= 1.6
            elif y >= size - edge or x >= size - edge:
                v += 1.8
            ramp = first // 16 * 16
            rows.append(max(ramp, min(ramp + 14, round(v))))
    return bytes(rows)


def write_gaf(entries):
    out = bytearray(struct.pack("<3I", 0x00010100, len(entries), 0)) + bytes(4 * len(entries))
    for n, (name, size, pixels) in enumerate(entries):
        out.extend(bytes(-len(out) % 4))
        at = len(out)
        struct.pack_into("<I", out, 12 + 4 * n, at)
        out += struct.pack("<HHI32sII", 1, 1, 0, name.encode(), at + 48, 10)
        out += struct.pack("<HHhhBBHIII", size, size, 0, 0, 9, 0, 0, 0, at + 72, 0) + pixels
    return bytes(out)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    made = build()
    used = sorted({p for s in made.values() for _, p in s.faces if isinstance(p, str) and p.startswith("ns_")})
    entries = []
    for t in used:
        _, mat, kind = t.split("_")
        size = 32 if kind[0] == "l" else 16
        entries.append((t, size, texture(mat, int(kind[1]), size)))
    (OUT / "armpw.3do").write_bytes(write_3do(made))
    (OUT / "slop_linnet.gaf").write_bytes(write_gaf(entries))
    print(sum(len(s.faces) for s in made.values()), "faces,", len(entries), "textures")


if __name__ == "__main__":
    main()
