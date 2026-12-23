"""Sharpens units from your own game files: closes holes, rounds hard edges, adds raised plates and refines textures. Nothing it makes may be committed.

    uv run --no-project units/sharpen.py armpw [more units] | --all [--game ~/.rwe/Data] [--store DIR]

Writes to dist/sharp (ignored by git), puts a client mod in btm's mod store and prints its digest.
Pieces, pivots, selection faces and names stay as they are.
"""
import argparse, collections, json, math, multiprocessing, os, pathlib, re, struct, sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tools"))
import details
import pack
import serve
from linnet import newell

ONE = 65536
OUT = HERE.parent / "dist/sharp"
WIDTH = 0.5  # the bevel's width in units, less on short edges
LIGHT = (-0.28, 0.88, -0.38)

sub = lambda a, b: [x - y for x, y in zip(a, b)]
dot = lambda a, b: sum(x * y for x, y in zip(a, b))
cross = lambda a, b: [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def unit(v):
    n = math.hypot(*v)
    return [x / n for x in v] if n > 1e-9 else [0.0, 0.0, 0.0]


def read(d):
    """The pieces with every face, the selection face and faces of under three corners included."""
    pieces, stack = [], [(0, -1)]
    while stack:
        at, parent = stack.pop()
        _, nv, np, sel, x, y, z, name, _, v, p, sib, child = struct.unpack_from("<13i", d, at)
        pts = [struct.unpack_from("<3i", d, v + 12 * i) for i in range(nv)]
        faces = []
        for i in range(np):
            col, n, _, ia, ta, _, _, own = struct.unpack_from("<8i", d, p + 32 * i)
            faces.append(([pts[k] for k in struct.unpack_from(f"<{n}H", d, ia)], serve.text(d, ta) if ta else col, own))
        pieces.append(dict(name=serve.text(d, name), parent=parent, at=(x, y, z), sel=sel, faces=faces))
        if sib:
            stack.append((sib, parent))
        if child:
            stack.append((child, len(pieces) - 1))
    return pieces


def area(p):
    return math.hypot(*newell([[c / ONE for c in q] for q in p])) / 2


def trim(p):
    """A face's corners without repeats: a textured triangle is stored as a quad with one corner twice."""
    return [q for i, q in enumerate(p) if q != p[i - 1]]


def slim(p):
    p = trim(p)
    return min(math.dist(q, p[i - 1]) for i, q in enumerate(p)) < 2.6 * ONE


def split(faces):
    """Every face's directed edges, cut where another corner lies on them, so that a long edge meets the two short ones beside it."""
    solid = [trim(p) for p, _, _ in faces]
    corners = {q for p in solid for q in p}
    out = []
    for p in solid:
        edges = []
        if len(p) > 2 and area(p) > 1e-4:
            for i, a in enumerate(p):
                b = p[(i + 1) % len(p)]
                d, on = sub(b, a), []
                size = dot(d, d)
                for c in corners:
                    if c != a and c != b:
                        t = dot(sub(c, a), d) / size
                        if 0 < t < 1 and max(abs(c[n] - a[n] - t * d[n]) for n in range(3)) < 0.02 * ONE:
                            on.append((t, c))
                path = [a] + [c for _, c in sorted(on)] + [b]
                edges += zip(path, path[1:])
        out.append(edges)
    return out


def sheets(faces):
    """The faces in groups that hang together by their edges, as lists of indexes."""
    edges = [{frozenset(e) for e in f} for f in split(faces)]
    left, out = [i for i, e in enumerate(edges) if e], []
    while left:
        group = [left.pop(0)]
        for g in group:  # grows while it is walked
            near = [i for i in left if edges[i] & edges[g]]
            left = [i for i in left if i not in near]
            group += near
        out.append(group)
    return out


def level(faces, height):
    """The indexes of flat sheets that lie level and need no other side: ground markings, shadows and one-sided floors."""
    out = set()
    for group in sheets(faces):
        ns = [unit(newell([[c / ONE for c in q] for q in trim(faces[i][0])])) for i in group]
        ys = [q[1] / ONE + height for i in group for q in faces[i][0]]
        if max(ys) - min(ys) < 0.1 and (all(n[1] < -0.9 for n in ns) or all(n[1] > 0.9 for n in ns) and max(ys) < 3):
            out |= set(group)
    return out


def open_loops(faces, cut=True):
    """The rims of the holes: rings of edges that only one face has, each in the direction that closes it."""
    uses = collections.Counter()
    if cut:
        for edges in split(faces):
            uses.update(edges)
    else:
        for p, _, _ in faces:
            p = trim(p)
            if len(p) > 2 and area(p) > 1e-4:
                uses.update((a, p[(i + 1) % len(p)]) for i, a in enumerate(p))
    ahead = collections.defaultdict(list)
    for (a, b), n in uses.items():
        for _ in range(n - uses.get((b, a), 0)):
            ahead[b].append(a)
    loops = []
    while any(ahead.values()):
        path = [next(a for a, b in ahead.items() if b)]
        while ahead[path[-1]]:
            q = ahead[path[-1]].pop()
            if q in path:
                k = path.index(q)
                loops.append(path[k:])
                path = path[:k + 1]
            else:
                path.append(q)
    return loops


def thicken(faces, colour, team):
    """Gives a loose sheet of one or two faces a back and sides: a cap would lie on the sheet itself."""
    out, left = [], [f for f in faces if len(set(f[0])) > 2 and area(f[0]) > 1e-4]
    out += [f for f in faces if f not in left]
    while left:
        group = [left.pop(0)]
        for g in group:  # grows while it is walked
            for f in left[:]:
                a, b = trim(g[0]), trim(f[0])
                if {frozenset(e) for e in zip(a, a[1:] + a[:1])} & {frozenset(e) for e in zip(b, b[1:] + b[:1])}:
                    group.append(f)
                    left.remove(f)
        out += group
        rims = open_loops(group)
        corners = {q for p, _, _ in group for q in p}
        if len(group) > 2 or len(rims) != 1 or set(rims[0]) != corners:
            continue
        up = unit([sum(c) for c in zip(*(newell([[c / ONE for c in q] for q in trim(p)]) for p, _, _ in group))])
        back = lambda q: tuple(round(c - n * 0.7 * ONE) for c, n in zip(q, up))
        paint = colour([t for _, t, _ in group if not team(t)] or [92], -1.2)
        out += [([back(q) for q in trim(p)][::-1], paint, 1) for p, _, _ in group]
        out += [([a, b, back(b), back(a)], paint, 1) for a, b in zip(rims[0], rims[0][1:] + rims[0][:1])]
    return out


def covered(tri, faces):
    """Whether a face of the unit already lies where this cap would go."""
    if area(tri) < 60:
        return False  # small parts keep their thickness: only a deck or a pad is worth sparing
    n, mid = unit(newell([[c / ONE for c in q] for q in tri])), [sum(c) / len(tri) for c in zip(*tri)]
    for p in faces:
        m = unit(newell([[c / ONE for c in q] for q in p]))
        if abs(dot(n, m)) < 0.98 or abs(dot(sub(mid, p[0]), m)) > 0.35 * ONE:
            continue
        if all(dot(cross(sub(p[(i + 1) % len(p)], a), sub(mid, a)), m) >= 0 for i, a in enumerate(p)):
            return True
    return False


def convex(p, up):
    return all(dot(cross(sub(p[i - 1], p[i - 2]), sub(p[i], p[i - 1])), up) >= -1e-3 * ONE * ONE for i in range(len(p)))


def close(faces, colour, team, shade=-2.4, others=(), root=False, small=False):
    """Caps every hole, in a darker shade of what is round it. A flat rim gets one face, a bent one the least area."""
    out, there = list(faces), [trim(p) for p, _, _ in faces if len(set(p)) > 2] + list(others)
    for loop in open_loops(faces, not small):
        n = len(loop)
        if n < 3 or small and area(loop) > 2.5:
            continue
        rise = unit(newell([[c / ONE for c in q] for q in loop]))[1]
        if rise > 0.3 and (root or area(loop) > 60):
            continue  # a pit, or a mouth that something stands in: the stock camera looks into it
        near = [t for p, t, _ in faces if len(set(p) & set(loop)) > 1]
        paint = colour([t for t in near if not team(t)] or [92], shade)
        up, mid = unit(newell([[c / ONE for c in q] for q in loop])), [sum(c) / n for c in zip(*loop)]
        if up != [0.0, 0.0, 0.0] and max(abs(dot(sub(q, mid), up)) for q in loop) < 0.15 * ONE and convex(loop, up):
            if not covered(loop, there):
                out.append((loop, paint, 1))
            continue
        # a cap that ran along the piece's own edges would lie on its own faces
        taken = {frozenset(e) for p, _, _ in faces for e in zip(trim(p), trim(p)[1:] + trim(p)[:1])}
        cost = lambda i, j: 1e6 if 1 < j - i < n - 1 and frozenset((loop[i], loop[j])) in taken else 0
        best = {(i, i + 1): (0, None) for i in range(n)}
        for gap in range(2, n):
            for i in range(n - gap):
                j = i + gap
                best[i, j] = min((best[i, k][0] + best[k, j][0] + area([loop[i], loop[k], loop[j]]) + cost(i, j), k) for k in range(i + 1, j))
        todo = [(0, n - 1)]
        while todo:
            i, j = todo.pop()
            k = best[i, j][1]
            if k is not None:
                if area([loop[i], loop[k], loop[j]]) > 1e-3 and not covered([loop[i], loop[k], loop[j]], there):
                    out.append(([loop[i], loop[k], loop[j]], paint, 1))
                todo += [(i, k), (k, j)]
    return out


# pictures of one thing (an emblem, a glowing exhaust, tracks), which a plate would cut up
PICTURE = re.compile(r"logo|arm32|tred|tread|track|panel2|flame|fire|glow|engine|exhaust|hatch|round|circ|glow|helipad|armplat|arm4b", re.I)
STEEL, DARK = 87, 93  # palette greys for the fittings


def prism(c, a, b, up, ra, rb, h, sides, paint, colour, taper=1.0, top=None):
    """A stud, drum or slat standing on a surface: c its foot, a and b along the surface, up away from it."""
    ring = lambda k, z: [[c[i] + k * (ra * math.cos(t) * a[i] + rb * math.sin(t) * b[i]) + up[i] * z for i in range(3)]
                         for t in (2 * math.pi * (n + 0.5) / sides for n in range(sides))]
    low, high = ring(1.0, 0.0), ring(taper, h)
    out = []
    for q in [[low[i], low[(i + 1) % sides], high[(i + 1) % sides], high[i]] for i in range(sides)] + [high]:
        cap = q is high
        n, mid = newell(q), [sum(x) / len(q) for x in zip(*q)]
        if dot(n, sub(mid, c)) < 0:
            q, n = q[::-1], [-x for x in n]
        lit = dot(unit(n), LIGHT)
        out.append(([tuple(round(x * ONE) for x in v) for v in q], top if cap and top is not None else colour([paint], 2 * lit), 1))
    return out


def fittings(q, up, painted, colour):
    """What a plate carries, by the way it faces: louvres on a back, a slot on a side. No studs or dots: they read as spots."""
    at = lambda u, v, h: [(1 - v) * ((1 - u) * q[0][i] + u * q[1][i]) + v * ((1 - u) * q[3][i] + u * q[2][i]) + up[i] * h for i in range(3)]
    a, wide = unit(sub(at(1, 0.5, 0), at(0, 0.5, 0))), math.dist(at(1, 0.5, 0), at(0, 0.5, 0))
    b = unit(cross(up, a))
    tall = math.dist(at(0.5, 1, 0), at(0.5, 0, 0))
    if abs(a[1]) > abs(b[1]):  # b runs up the face
        a, b, wide, tall = b, a, tall, wide
    out, mid = [], at(0.5, 0.5, 0.3)
    shift = lambda x, y: [m + x * i + y * j for m, i, j in zip(mid, a, b)]
    if up[2] > 0.7:
        for k in range(4):
            out += prism(shift(0, tall * (0.18 - 0.12 * k)), a, b, up, wide * 0.3, tall * 0.055, 0.45, 4, DARK - 1, colour, 0.75)
    elif not painted and abs(up[0]) > 0.6:
        out += prism(shift(0, tall * 0.1), a, b, up, wide * 0.17, tall * 0.08, 0.12, 4, DARK, colour, 0.9)
    return out


def drum(faces, colour):
    """A joint on the piece's pivot, across the unit, so that a limb turns about something and no gap shows behind it."""
    pts = [[c / ONE for c in q] for p, _, _ in faces for q in p]
    if not pts:
        return []
    lo, hi = [min(c) for c in zip(*pts)], [max(c) for c in zip(*pts)]
    size = [h - l for l, h in zip(lo, hi)]
    # only for a limb: a piece that starts at its pivot and is of a middling size
    if not 3 < max(size) < 24 or any(l > 1.5 or h < -1.5 for l, h in zip(lo, hi)):
        return []
    rad, mid, half = min(1.5, 0.3 * min(size[1:])), (lo[0] + hi[0]) / 2, size[0] / 2 + 0.35
    out = []
    for k in (-1, 1):
        out += prism([mid, 0, 0], [0, 1, 0], [0, 0, 1], [k, 0, 0], rad, rad, half, 10, DARK, colour)
    return out


def barrel(faces, colour):
    """Bands round a long forward gun, and a bore in its mouth."""
    groups, left = [], [f for f in faces if len(trim(f[0])) > 2]
    while left:
        group, seen = [], set(left[0][0])
        grown = True
        while grown:
            more = [f for f in left if set(f[0]) & seen]
            left = [f for f in left if not set(f[0]) & seen]
            seen |= {q for f in more for q in f[0]}
            group, grown = group + more, bool(more)
        groups.append(group)
    out, guns = [], []
    for group in groups:
        pts = [[c / ONE for c in q] for p, _, _ in group for q in p]
        lo, hi = [min(c) for c in zip(*pts)], [max(c) for c in zip(*pts)]
        if hi[2] - lo[2] < 2 * max(hi[0] - lo[0], hi[1] - lo[1]) or hi[2] - lo[2] < 8 or lo[2] > -8:
            continue
        w, h = hi[0] - lo[0], hi[1] - lo[1]
        if min(w, h) < 0.45 * max(w, h) or any(isinstance(t, str) and re.search("tred|tread|track", t, re.I) for _, t, _ in group):
            continue  # a wing, a skid or a track
        guns.append((sum(v[1] for v in pts) / len(pts), group, lo, hi))
    for _, group, lo, hi in sorted(guns, key=lambda g: -g[0])[:1]:  # the upper one, where there is a mount below it
        for f in (0.3, 0.42):
            z, cut = lo[2] + f * (hi[2] - lo[2]), set()
            for p, _, _ in group:
                q = [[c / ONE for c in v] for v in trim(p)]
                for v, w in zip(q, q[1:] + q[:1]):
                    if (v[2] - z) * (w[2] - z) < 0:
                        t = (z - v[2]) / (w[2] - v[2])
                        cut.add((round(v[0] + t * (w[0] - v[0]), 3), round(v[1] + t * (w[1] - v[1]), 3)))
            if len(cut) < 3:
                continue
            cx, cy = (sum(c) / len(cut) for c in zip(*cut))
            ring = sorted(cut, key=lambda v: math.atan2(v[1] - cy, v[0] - cx))
            grow = [(v[0] + 0.3 * (v[0] - cx) / max(math.dist(v, (cx, cy)), 0.1), v[1] + 0.3 * (v[1] - cy) / max(math.dist(v, (cx, cy)), 0.1)) for v in ring]
            quads = [[(*v, z - 0.45), (*w, z - 0.45), (*w, z + 0.45), (*v, z + 0.45)] for v, w in zip(grow, grow[1:] + grow[:1])]
            for q in quads + [[(*v, z - 0.45) for v in grow], [(*v, z + 0.45) for v in grow]]:
                n = newell(q)
                if dot(n, sub([sum(c) / len(q) for c in zip(*q)], [cx, cy, z])) < 0:
                    q, n = q[::-1], [-c for c in n]
                out.append(([tuple(round(c * ONE) for c in v) for v in q], colour([DARK - 2], 2 * dot(unit(n), LIGHT)), 1))
        mouth = [(trim(p), unit(newell([[c / ONE for c in v] for v in trim(p)]))) for p, _, _ in group
                 if min(v[2] for v in p) / ONE < lo[2] + 0.1]
        mouth = [(p, n) for p, n in mouth if n[2] < -0.6]
        if mouth:
            p, n = max(mouth, key=lambda m: area(m[0]))
            c = [sum(v[i] for v in p) / len(p) / ONE for i in range(3)]
            a = unit(cross(n, (0, 1, 0)))
            b, rad = cross(n, a), 0.3 * math.sqrt(area(p))
            out += prism(c, a, b, n, rad, rad, 0.3, 10, STEEL, colour, 0.9)
            out += prism([x + 0.3 * y for x, y in zip(c, n)], a, b, n, rad * 0.6, rad * 0.6, 0.05, 8, DARK, colour, 1.0, 95)
    return out


def flash(faces):
    """A muzzle flash of our own in place of the piece's: a jagged burst, white at the mouth and red at its tips, with four
    side jets. The game has no glow or transparency, so the heat is all in the colour steps."""
    pts = [[c / ONE for c in q] for p, _, _ in faces for q in p]
    if not pts:
        return faces
    lo, hi = [min(c) for c in zip(*pts)], [max(c) for c in zip(*pts)]
    size = [h - l for l, h in zip(lo, hi)]
    if size[2] < 1.2 * max(size[:2]):  # not a forward flash: leave it
        return faces
    x, y, z = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, hi[2]
    long, wide = size[2] * 1.1, max(size[:2]) * 0.8
    out = []

    def skin(rings, paints):
        whole = [sum(c) / sum(map(len, rings)) for c in zip(*(v for g in rings for v in g))]
        for a, b, pair in zip(rings, rings[1:], paints):
            mid = [sum(c) / (2 * len(a)) for c in zip(*a, *b)]
            for i in range(len(a)):
                j = (i + 1) % len(a)
                for q in ([a[i], a[j], b[j]], [a[i], b[j], b[i]]):
                    n = newell(q)
                    if math.hypot(*n) < 1e-4:
                        continue
                    if dot(n, sub([sum(c) / 3 for c in zip(*q)], mid)) < 0:
                        q = q[::-1]
                    out.append(([tuple(round(c * ONE) for c in v) for v in q], pair[i % 2], 1))

    def burst(back, reach, fat, sides, turn, steps, paints):
        """Rings along the shot, every other corner drawn in and set back, so its edge is ragged."""
        rings = []
        for along, rad in steps:
            ring = []
            for i in range(sides):
                t, odd = 2 * math.pi * i / sides + turn, i % 2
                ring.append([x + fat * rad * (0.55 if odd else 1) * math.cos(t), y + fat * rad * (0.55 if odd else 1) * math.sin(t),
                             z - back - reach * along * (0.8 if odd else 1)])
            rings.append(ring)
        skin(rings, paints)

    burst(0, long, wide, 10, 0.3, [(0, 0.45), (0.12, 1.0), (0.32, 1.15), (0.62, 0.55), (1.0, 0.03)],
          [(255, 192), (192, 194), (194, 197), (197, 201)])
    for k in range(4):  # the jets, out of the sides of the mouth and a little forward
        t = math.pi / 4 + k * math.pi / 2
        d = unit([math.cos(t), math.sin(t), -0.55])
        a = unit(cross(d, (0, 0, 1)))
        b = cross(d, a)
        foot = [x + 0.3 * wide * d[0], y + 0.3 * wide * d[1], z - 0.12 * long]
        reach = wide * (2.0 if k % 2 else 1.6)
        ring = lambda f, w: [[foot[i] + d[i] * reach * f + wide * w * (math.cos(g) * a[i] + math.sin(g) * b[i]) for i in range(3)]
                             for g in (0.0, math.pi / 2, math.pi, 3 * math.pi / 2)]
        skin([ring(0, 0.3), ring(0.45, 0.34), ring(1.0, 0.02)], [(192, 193), (195, 198)])
    return out


def plate(faces, colour, team, crop, louvred=True):
    """Lays a raised plate with sloped sides on every large four-sided face, and puts fittings on it."""
    out = []
    for p, paint, own in faces:
        out.append((p, paint, own))
        q = [[c / ONE for c in v] for v in p]
        if len(set(p)) != 4 or len(p) != 4 or not isinstance(paint, str) or area(p) < 14 or PICTURE.search(paint) and not team(paint):
            continue
        if min(math.dist(q[i], q[i - 1]) for i in range(4)) < 3:
            continue
        up = unit(newell(q))
        at = lambda u, v, h: tuple(round(((1 - v) * ((1 - u) * q[0][a] + u * q[1][a]) + v * ((1 - u) * q[3][a] + u * q[2][a]) + up[a] * h) * ONE) for a in range(3))
        ring = lambda e, h: [at(e, e, h), at(1 - e, e, h), at(1 - e, 1 - e, h), at(e, 1 - e, h)]
        low, high = ring(0.14, 0.0), ring(0.2, 0.3)
        for i in range(4):
            j = (i + 1) % 4
            side = [low[i], low[j], high[j], high[i]]
            lit = dot(unit(newell([[c / ONE for c in v] for v in side])), LIGHT)
            edge = 1.4 if lit > dot(up, LIGHT) + 0.02 else -1.7  # the slopes facing the light are bright, the others dark
            out.append((side, paint, 0) if team(paint) else (side, colour([paint], edge), 1))
        out.append((high, paint if team(paint) else crop(paint), own))
        if louvred:
            out += fittings(q, up, team(paint), colour)
    return out


def bevel(faces, colour, team, width, share):
    """Draws every face in from the edges it shares, and fills the gaps with bevel strips and corner caps."""
    faces = [(trim(p) if len(set(p)) > 2 else p, t, own) for p, t, own in faces]
    solid = [k for k, (p, _, _) in enumerate(faces) if len(set(p)) == len(p) > 2 and math.hypot(*newell([[c / ONE for c in q] for q in p])) > 1e-4]
    edges = collections.defaultdict(list)
    for k in solid:
        p = faces[k][0]
        for i, a in enumerate(p):
            edges[frozenset((a, p[(i + 1) % len(p)]))].append((k, i))
    shared = {e for e, u in edges.items() if len(u) == 2 and u[0][0] != u[1][0]
              and faces[u[0][0]][0][u[0][1]] != faces[u[1][0]][0][u[1][1]]}
    normal = {k: unit(newell([[c / ONE for c in q] for q in faces[k][0]])) for k in solid}
    # flat panels keep their joins, and a strip drawn from both sides keeps its width
    shared = {e for e in shared if -0.98 < dot(normal[edges[e][0][0]], normal[edges[e][1][0]]) < 0.985}
    moved, around, out = {}, collections.defaultdict(list), []
    for k, (p, paint, own) in enumerate(faces):
        if k not in normal:
            out.append((p, paint, own))
            continue
        q, n = [[c / ONE for c in v] for v in p], len(p)
        short = min(math.dist(q[i], q[(i + 1) % n]) for i in range(n))
        for i in range(n):
            into, on = unit(sub(q[i], q[i - 1])), unit(sub(q[(i + 1) % n], q[i]))
            w = min(width, short * share)
            w0 = w if frozenset((p[i - 1], p[i])) in shared else 0
            w1 = w if frozenset((p[i], p[(i + 1) % n])) in shared else 0
            s = dot(cross(into, on), normal[k])  # the sine of the corner
            shift = [0.0] * 3 if abs(s) < 0.15 else [(on[a] * w0 - into[a] * w1) / s for a in range(3)]
            size = math.hypot(*shift)
            if size > 2 * w > 0:
                shift = [c * 2 * w / size for c in shift]
            new = tuple(round((a + b) * ONE) for a, b in zip(q[i], shift))
            moved[k, i] = new
            around[p[i]].append((k, new))
        new = [moved[k, i] for i in range(n)]
        out.append((new + new[-1:] if n == 3 and isinstance(paint, str) else new, paint, own))

    def add(pts, ks):
        pts = list(dict.fromkeys(pts))
        if len(pts) < 3:
            return
        want = unit([sum(normal[k][a] for k in ks) for a in range(3)])
        n = newell([[c / ONE for c in p] for p in pts])
        if math.hypot(*n) < 1e-3:
            return
        if dot(n, want) < 0:
            pts = pts[::-1]
        paints = [faces[k][1] for k in ks]
        plain = [t for t in paints if not team(t)]
        if any(team(faces[k][1]) and slim(faces[k][0]) for k in ks):
            plain, paints = [], [t for t in paints if team(t)]  # a narrow team stripe keeps its width
        if plain:
            out.append((pts, colour(plain, dot(want, LIGHT)), 1))
        else:  # team colour all round: keep the team texture, whose faces need four corners
            for i in range(1, len(pts) - 1, 2):
                out.append(([pts[0], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]], paints[0], 0))

    for e in shared:
        (k, i), (m, j) = edges[e]
        add([moved[k, i], moved[k, (i + 1) % len(faces[k][0])], moved[m, j], moved[m, (j + 1) % len(faces[m][0])]], [k, m])
    for v, got in around.items():
        pts = list(dict.fromkeys(p for _, p in got))
        if len(pts) < 3:
            continue
        up = unit([sum(normal[k][a] for k, _ in got) for a in range(3)])
        if up == [0.0, 0.0, 0.0]:
            continue
        side = unit(cross(up, (1, 0, 0) if abs(up[0]) < 0.8 else (0, 1, 0)))
        other, mid = cross(up, side), [sum(c) / len(pts) for c in zip(*pts)]
        pts.sort(key=lambda p: math.atan2(dot(sub(p, mid), other), dot(sub(p, mid), side)))
        add(pts, [k for k, _ in got])
    return out


def write(pieces):
    out, names = bytearray(52 * len(pieces)), {}

    def put(blob):
        out.extend(bytes(-len(out) % 4))
        at = len(out)
        out.extend(blob)
        return at

    def name(t):
        if t not in names:
            names[t] = put(t.encode("latin-1") + b"\0")
        return names[t]

    for i, p in enumerate(pieces):
        points, prims = {}, []
        for pts, paint, own in p["faces"]:
            idx = [points.setdefault(q, len(points)) for q in pts]
            at, tex = put(struct.pack(f"<{len(idx)}H", *idx)), isinstance(paint, str)
            prims.append(struct.pack("<8i", 0 if tex else paint, len(idx), 0, at, name(paint) if tex else 0, 0, 0, own))
        kids = [j for j, q in enumerate(pieces) if q["parent"] == i]
        after = [j for j in range(i + 1, len(pieces)) if pieces[j]["parent"] == p["parent"]]
        v, f = put(b"".join(struct.pack("<3i", *q) for q in points)), put(b"".join(prims))
        struct.pack_into("<13i", out, 52 * i, 1, len(points), len(prims), p["sel"], *p["at"], name(p["name"]), 0, v, f,
                         52 * after[0] if after else 0, 52 * kids[0] if kids else 0)
    return bytes(out)


def double(w, h, px):
    """Scale2x: twice the size, with diagonal steps smoothed and no new colours."""
    out = bytearray(4 * w * h)
    for y in range(h):
        for x in range(w):
            c = px[y * w + x]
            u, d = px[max(y - 1, 0) * w + x], px[min(y + 1, h - 1) * w + x]
            l, r = px[y * w + max(x - 1, 0)], px[y * w + min(x + 1, w - 1)]
            four = [c] * 4
            if u != d and l != r:
                four = [l if l == u else c, r if u == r else c, l if l == d else c, r if d == r else c]
            for i, v in enumerate(four):
                out[(2 * y + i // 2) * 2 * w + 2 * x + i % 2] = v
    return 2 * w, 2 * h, bytes(out)


def gaf(entries):
    out = bytearray(struct.pack("<3I", 0x00010100, len(entries), 0)) + bytes(4 * len(entries))
    for n, (name, (w, h, px)) in enumerate(entries):
        out.extend(bytes(-len(out) % 4))
        at = len(out)
        struct.pack_into("<I", out, 12 + 4 * n, at)
        out += struct.pack("<HHI32sII", 1, 1, 0, name.encode(), at + 48, 10)
        out += struct.pack("<HHhhBBHIII", w, h, 0, 0, 9, 0, 0, 0, at + 72, 0) + px
    return bytes(out)


def limits(pieces):
    """The unit's bounds at rest, muzzle flashes and selection face left out."""
    pts = []
    for p in pieces:
        p["o"] = [a / ONE + (pieces[p["parent"]]["o"][i] if p["parent"] >= 0 else 0) for i, a in enumerate(p["at"])]
        if not re.search("fire|flare|flash", p["name"].lower()):
            pts += [[c / ONE + o for c, o in zip(v, p["o"])] for k, (f, _, _) in enumerate(p["faces"]) if k != p["sel"] for v in f]
    return ([min(c) for c in zip(*pts)], [max(c) for c in zip(*pts)]) if pts else ([0] * 3, [0] * 3)


def spread(work, names):
    """Does the units side by side on most of the machine's cores, where it can fork, and one by one elsewhere."""
    global _work
    _work = work
    jobs = min(len(names), max(1, (os.cpu_count() or 1) * 3 // 4))
    if jobs < 2 or "fork" not in multiprocessing.get_all_start_methods():
        return [work(n) for n in names]
    with multiprocessing.get_context("fork").Pool(jobs) as pool:
        return pool.map(_do, names, chunksize=2)


def _do(name):
    return _work(name)


def every_unit(game):
    """The models of all the units the game defines."""
    found = set()
    for f in game.list("units"):
        if f.endswith(".fbi"):
            m = re.search(r"(?im)^\s*objectname\s*=\s*([^;]*);", game.read("units/" + f).decode("latin-1"))
            name = (m[1].strip() if m else f[:-4]).lower()
            if game.exists(f"objects3d/{name}.3do"):
                found.add(name)
    return sorted(found)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("units", nargs="*")
    ap.add_argument("--out", type=pathlib.Path, default=OUT)
    ap.add_argument("--all", action="store_true", help="every unit of the game")
    ap.add_argument("--game", type=pathlib.Path, default=pathlib.Path(os.environ.get("TA_DIR", "~/.rwe/Data")))
    ap.add_argument("--store", type=pathlib.Path, default=pack.default_store())
    a = ap.parse_args()
    lib = serve.Library(a.game.expanduser())
    names = every_unit(lib.game) if a.all else a.units
    if not names:
        ap.error("name a unit, or give --all")
    fine, mean = {}, {}

    def frame(t):
        d, frames = lib.tex.get(t.lower(), (None, []))
        return serve.pixels(d, frames[0]) if len(frames) == 1 else None  # animated and team textures stay the game's

    def team(t):
        return isinstance(t, str) and len(lib.tex.get(t.lower(), (None, []))[1]) == 10

    def colour(paints, lit):
        rgb = []
        for t in paints:
            if t not in mean:
                if isinstance(t, str):
                    d, frames = lib.tex.get(t.lower(), (None, []))
                    got = serve.pixels(d, frames[0]) if frames else None
                    mean[t] = [sum(lib.palette[c][k] for c in got[2]) / len(got[2]) for k in range(3)] if got else [128] * 3
                else:
                    mean[t] = lib.palette[t & 255]
            rgb.append(mean[t])
        # brighter than the faces beside it on top, darker below: this is what reads as a crisp edge
        want = [sum(c) / len(rgb) * (1.02 + 0.2 * lit) for c in zip(*rgb)]
        return min(range(1, 256), key=lambda i: sum((x - y) ** 2 for x, y in zip(lib.palette[i], want)))

    def refine(t):
        t = t.lower()
        if t not in fine:
            got = None if t.endswith("~c") else frame(t)
            while got and max(got[:2]) <= 64:
                got = double(*got)
            fine[t] = got
        return fine[t]

    def crop(t):
        """The middle of a texture, for a plate: the picture then runs on across it."""
        got = refine(t)
        if not got:
            return t
        w, h, px = got
        x, y, cw, ch = w // 5, h // 5, w - 2 * (w // 5), h - 2 * (h // 5)
        fine[t.lower() + "~c"] = cw, ch, b"".join(px[r * w + x:r * w + x + cw] for r in range(y, y + ch))
        return t.lower() + "~c"

    def sharpen(name):
        pieces = read(lib.game.read(f"objects3d/{name}.3do"))
        holes, left, used = 0, 0, {}
        extras, bounds = details.load(name), limits(pieces)
        lost = {f.get("piece", "").lower() for f in extras.get("add", [])} - {p["name"].lower() for p in pieces}
        if lost:
            raise details.Bad(f"{name} has no piece called {', '.join(sorted(lost))}")
        stock = [(p, f) for p in pieces for k, (f, _, _) in enumerate(p["faces"]) if k != p["sel"] and len(set(f)) > 2 and not re.search("fire|flare|flash", p["name"].lower())]
        before = sum(len(p["faces"]) for p in pieces)
        for p in pieces:
            # the selection face is not drawn: it stays as it is, first in its piece
            kept = [p["faces"].pop(p["sel"])] if 0 <= p["sel"] < len(p["faces"]) else []
            if re.search("fire|flare|flash", p["name"].lower()):
                p["faces"], p["sel"] = kept + flash(p["faces"]), 0 if kept else p["sel"]
                continue
            rule = lambda r: not details.off(extras, p["name"], r)
            holes += len(open_loops(p["faces"]))
            flat = level(p["faces"], p["o"][1])
            extra_flat = [f for i, f in enumerate(p["faces"]) if i in flat]
            p["faces"] = [f for i, f in enumerate(p["faces"]) if i not in flat]
            if rule("close"):
                near = [[tuple(round(c + (a - b) * ONE) for c, a, b in zip(v, q["o"], p["o"])) for v in trim(f)] for q, f in stock if q is not p]
                near += [trim(f[0]) for f in extra_flat]
                p["faces"] = close(thicken(p["faces"], colour, team), colour, team, others=near, root=p["parent"] < 0)
            limb = p["parent"] > 0 and pieces[p["parent"]]["parent"] >= 0
            extra = barrel(p["faces"], colour) if p["parent"] >= 0 and rule("barrel") else []
            extra += drum(p["faces"], colour) if limb and rule("drum") else []
            extra += details.faces(name, extras, p["name"], p["o"], bounds, ONE)
            if rule("bevel"):
                p["faces"] = bevel(p["faces"], colour, team, WIDTH, 0.2)
                p["faces"] = bevel(p["faces"], colour, team, WIDTH * 0.4, 0.28)  # again, which rounds the first bevel
            p["faces"] = close(p["faces"], colour, team, 0, small=True)  # slivers where three or more faces met at one edge
            left += sum(area(q) > 2.5 for q in open_loops(p["faces"], False))
            p["faces"] = (plate(p["faces"], colour, team, crop, rule("louvre")) if rule("plate") else p["faces"]) + extra + extra_flat
            for i, (pts, t, own) in enumerate(p["faces"]):
                if isinstance(t, str) and len(pts) == 4:
                    if refine(t):
                        p["faces"][i] = (pts, ("ns_" + t.lower())[:31], own)
                        used[("ns_" + t.lower())[:31]] = fine[t.lower()]
            if kept:
                p["faces"], p["sel"] = kept + p["faces"], 0
        return name, write(pieces), used, f"{name}: {before} faces to {sum(len(p['faces']) for p in pieces)}, {holes} open rims, {left} left"
    files, textures = {}, {}
    for name, blob, used, said in spread(sharpen, names):
        files[f"objects3d/{name}.3do"] = blob
        for t, v in used.items():
            if textures.setdefault(t, v) != v:
                sys.exit(f"two textures are both called {t}")
        print(said, file=sys.stderr)
    files["textures/slop_sharp.gaf"] = gaf(sorted(textures.items()))
    parts = []
    for path, blob in files.items():
        (a.out / path).parent.mkdir(parents=True, exist_ok=True)
        (a.out / path).write_bytes(blob)
        parts.append({"kind": "data", "path": path, "digest": pack.put(a.store, blob), "synced": False})
    manifest = {"format": 1, "name": "Total Slopification sharp units", "version": "0.1.0", "parts": parts}
    print(pack.put(a.store, json.dumps(manifest, indent=1).encode()))


if __name__ == "__main__":
    main()
