"""Prints where a unit's pieces and larger surfaces are, to place fittings by. For looking at only: don't save it.

    uv run --no-project units/info.py armstump
"""
import os, pathlib, sys

import gamefiles, sharpen
from linnet import newell

import math
game = gamefiles.Namespace(pathlib.Path(os.environ.get("TA_DIR", "~/.rwe/Data")).expanduser())
ps = sharpen.read(game.read(f"objects3d/{sys.argv[1]}.3do"))
for p in ps:
    p["o"] = [a / 65536 + (ps[p["parent"]]["o"][i] if p["parent"] >= 0 else 0) for i, a in enumerate(p["at"])]
lo, hi = sharpen.limits(ps)
print("unit bounds", [round(c, 1) for c in lo], [round(c, 1) for c in hi], "(x side, y up, -z forward). Fittings use each piece's own coordinates.")
for p in ps:
    fs = [([[c / 65536 for c in v] for v in f], t) for k, (f, t, _) in enumerate(p["faces"]) if k != p["sel"] and len(f) > 2]
    print(f"\n{p['name']}  under {ps[p['parent']]['name'] if p['parent'] >= 0 else '-'}  pivot in unit {[round(c, 1) for c in p['o']]}")
    if not fs:
        print("   no drawn faces")
        continue
    vs = [v for f, _ in fs for v in f]
    print("   own bounds", [round(min(c), 1) for c in zip(*vs)], [round(max(c), 1) for c in zip(*vs)])
    rows = []
    for f, t in fs:
        n = newell(f)
        a = math.hypot(*n)
        if a / 2 > 3:
            rows.append((a / 2, [round(sum(c) / len(f), 1) for c in zip(*f)], [round(c / a, 1) for c in n], [round(max(c) - min(c), 1) for c in zip(*f)], t))
    for a, c, n, s, t in sorted(rows, reverse=True, key=lambda r: r[0])[:40]:
        print(f"   surface {a:5.0f}  centre {c}  facing {n}  spans {s}  {t}")
