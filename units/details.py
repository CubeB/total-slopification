"""The fittings a unit gets of its own, from units/details/<unit>.json, on top of what sharpen.py does to every unit.

    {"off": {"turret": ["plate", "drum", "barrel"]},
     "add": [{"piece": "base", "kind": "box", "at": [0, 5, 8], "size": [6, 1, 2], "paint": "dark"}, ...]}

"off" switches the general rules off for a piece ("*" for all): "plate" (raised plates, louvres and slots), "drum" (joints), "barrel" (bands
and bore), "louvre" (only the louvres and slots), "close" (filling holes), "bevel" (rounding). "add" places fittings, in units, in the piece's own coordinates: x to the side, y up, -z forward, from its pivot.

    box      at (centre), size [x, y, z]; taper 0.3 to 1 narrows its top; turn [x, y, z] degrees
    tube     from, to, r; r2 for the far end; sides 4 to 12
    louvres  at (centre on the surface), face "+x" "-x" "+y" "+z" "-z", size [width, height], count 2 to 6

Any of them takes "paint" (steel, light, dark, black, team, glass, amber) and "mirror": true, which adds its twin at -x.
"mirror": -0.5 mirrors about x = -0.5 instead, for a piece that is off centre. A turn of [30, 0, 0] tips a box's top backward (+z),
[0, 0, -30] tips it to +x: to lie on a slope, turn by the angle of its "facing" from up.
Files hold only our own fittings: never a stock model's corners or faces.
"""
import json, math, pathlib

from linnet import newell

DIR = pathlib.Path(__file__).resolve().parent / "details"
PAINT = {"light": 84, "steel": 88, "dark": 92, "black": 94, "glass": 135, "amber": 198}
RULES = {"plate", "drum", "barrel", "louvre", "close", "bevel"}
MOST = 48  # fittings a unit
LIGHT = (-0.28, 0.88, -0.38)
AXES = {"x": (1, 0, 0), "y": (0, 1, 0), "z": (0, 0, 1)}


class Bad(Exception):
    pass


def load(unit):
    f = DIR / f"{unit}.json"
    d = json.loads(f.read_text("utf-8")) if f.exists() else {}
    if set(d) - {"off", "add", "note"}:
        raise Bad(f"{unit}: unknown keys {set(d) - {'off', 'add', 'note'}}")
    for piece, rules in d.get("off", {}).items():
        if set(rules) - RULES:
            raise Bad(f"{unit}: {piece}: unknown rule in {rules}")
    if len(d.get("add", [])) > MOST:
        raise Bad(f"{unit}: over {MOST} fittings")
    return d


def off(d, piece, rule):
    o = {k.lower(): v for k, v in d.get("off", {}).items()}
    return rule in o.get("*", []) or rule in o.get(piece.lower(), [])


def turned(p, turn):
    x, y, z = p
    for axis, deg in enumerate(turn):
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        if axis == 0:
            y, z = y * c - z * s, y * s + z * c
        elif axis == 1:
            x, z = x * c + z * s, -x * s + z * c
        else:
            x, y = x * c - y * s, x * s + y * c
    return x, y, z


def solid(rings):
    """The sides and ends of a row of rings, each turned outward."""
    n = len(rings[0])
    faces = [[a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]] for a, b in zip(rings, rings[1:]) for i in range(n)] + [rings[0], rings[-1]]
    mid = [sum(c) / sum(map(len, rings)) for c in zip(*(p for r in rings for p in r))]
    out = []
    for f in faces:
        v, m = newell(f), [sum(c) / len(f) for c in zip(*f)]
        out.append(f[::-1] if sum(a * (b - c) for a, b, c in zip(v, m, mid)) < 0 else f)
    return out


def box(at, size, taper=1.0, turn=(0, 0, 0), plain=False):
    x, y, z = (s / 2 for s in size)
    cut = min(0.35, x * 0.35, z * 0.35)  # the corners are cut, as the bevels do on the unit
    ring = lambda h, k, c: [((sx * x * k - (sx * c if a else 0)), h, (sz * z * k - (0 if a else sz * c))) for sx, sz, a in
                            ((-1, -1, 0), (-1, -1, 1), (1, -1, 1), (1, -1, 0), (1, 1, 0), (1, 1, 1), (-1, 1, 1), (-1, 1, 0))]
    if plain:  # four corners, for a texture
        ring = lambda h, k, c: [(sx * x * k, h, sz * z * k) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    lip = min(0.3, y * 0.5)
    rings = [ring(-y, 1, cut), ring(y - lip, 1 + (taper - 1) * 0.8, cut), ring(y, max(taper - lip / max(x, z), 0.2), cut)]
    move = lambda p: tuple(a + b for a, b in zip(turned(p, turn), at))
    return solid([[move(p) for p in r] for r in rings])


def tube(a, b, r, r2=None, sides=8):
    d = [q - p for p, q in zip(a, b)]
    size = math.hypot(*d)
    d = [c / size for c in d]
    ref = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
    s = [d[1] * ref[2] - d[2] * ref[1], d[2] * ref[0] - d[0] * ref[2], d[0] * ref[1] - d[1] * ref[0]]
    m = math.hypot(*s)
    s = [c / m for c in s]
    t = [d[1] * s[2] - d[2] * s[1], d[2] * s[0] - d[0] * s[2], d[0] * s[1] - d[1] * s[0]]
    ring = lambda o, q: [tuple(o[i] + q * (math.cos(g) * s[i] + math.sin(g) * t[i]) for i in range(3))
                         for g in (2 * math.pi * (k + 0.5) / sides for k in range(sides))]
    return solid([ring(a, r), ring(b, r if r2 is None else r2)])


def louvres(at, face, size, count):
    sign, axis = (1 if face[0] == "+" else -1), face[1]
    w, h = size
    out = []
    for k in range(count):
        off = h * ((k + 0.5) / count - 0.5)
        thick = h / count * 0.55
        if axis == "y":
            out += box((at[0], at[1] + 0.15, at[2] + off), (w, 0.5, thick), 0.8)
        else:
            c = [at[0], at[1] + off, at[2]]
            c["xz".index(axis) * 2] += sign * 0.15
            out += box(c, (0.5, thick, w) if axis == "x" else (w, thick, 0.5), 0.8)
    return out


def number(unit, f, key, count, low=None):
    v = f.get(key)
    if not isinstance(v, list) or len(v) != count or not all(isinstance(c, (int, float)) and math.isfinite(c) for c in v):
        raise Bad(f"{unit}: {key} of {f} must be {count} numbers")
    if low is not None and min(v) < low:
        raise Bad(f"{unit}: {key} of {f}: nothing under {low} units, it only flickers")
    return v


def faces(unit, d, piece, origin, bounds, one):
    """The faces of a piece's fittings, as sharpen.py takes them. bounds: the stock unit's, which nothing may leave."""
    out = []
    for f in d.get("add", []):
        if f.get("piece", "").lower() != piece.lower():
            continue
        kind, paint = f.get("kind"), f.get("paint", "steel")
        if paint != "team" and paint not in PAINT:
            raise Bad(f"{unit}: unknown paint {paint}")
        if kind == "box":
            made = box(number(unit, f, "at", 3), number(unit, f, "size", 3, 0.4), max(0.3, min(1.0, f.get("taper", 1.0))), number(unit, f, "turn", 3) if "turn" in f else (0, 0, 0), paint == "team")
        elif kind == "tube":
            a, b, r = number(unit, f, "from", 3), number(unit, f, "to", 3), f.get("r", 0)
            if r < 0.4 or math.dist(a, b) < 0.4 or not 4 <= f.get("sides", 8) <= 12:
                raise Bad(f"{unit}: {f}: a tube needs r and length of 0.4 or more, and 4 to 12 sides")
            if max(r, f.get("r2", r)) < 0.9 and math.dist(a, b) < 1.2:
                raise Bad(f"{unit}: {f}: that is a stud, and studs look like acne")
            made = tube(a, b, r, max(0.2, f.get("r2", r)), f.get("sides", 8))
        elif kind == "louvres":
            if f.get("face") not in ("+x", "-x", "+y", "+z", "-z") or not 2 <= f.get("count", 3) <= 6:
                raise Bad(f"{unit}: {f}: louvres need a face and a count of 2 to 6")
            made = louvres(number(unit, f, "at", 3), f["face"], number(unit, f, "size", 2, 1.0), f.get("count", 3))
        else:
            raise Bad(f"{unit}: unknown kind {kind}")
        if f.get("mirror"):
            about = 0 if f["mirror"] is True else 2 * float(f["mirror"])
            made = made + [[(about - x, y, z) for x, y, z in q][::-1] for q in made]
        for q in made:
            for p in q:
                for i in range(3):
                    slack = 0.8 if i == 1 else 1.0
                    if not bounds[0][i] - slack <= p[i] + origin[i] <= bounds[1][i] + slack:
                        raise Bad(f"{unit}: {f} reaches {p[i] + origin[i]:.1f} on {'xyz'[i]}, outside the unit's {bounds[0][i]:.1f} to {bounds[1][i]:.1f}")
            pts = [tuple(round(c * one) for c in p) for p in q]
            n = newell(q)
            size = math.hypot(*n)
            if size < 1e-6:
                continue
            if paint == "team":
                for i in range(1, len(pts) - 1, 2):
                    out.append(([pts[0], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]], "32xlogos", 0))
            else:
                lit = sum(a * b for a, b in zip(n, LIGHT)) / size
                ramp = PAINT[paint] // 16 * 16
                out.append((pts, max(ramp + 1, min(ramp + 14, round(PAINT[paint] - 3 * lit))), 1))
    return out
