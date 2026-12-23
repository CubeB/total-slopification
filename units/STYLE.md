# Unit style guide

How to make units that sit well beside Total Annihilation's, with designs of our own. Linnet (`units/linnet.py`) is the worked example.

## What the audit found

Measured on 2026-12-23 over the 278 stock Arm and Core models that have a unit definition, from local game files.
Shares are of surface area.

| | Arm | Core | What it means for us |
| --- | --- | --- | --- |
| Faces a model, median | 82 | 83 | Shapes are few and large. More faces may round a form, not add clutter |
| Width, median | 36 | 37 | A unit is about 36 pixels wide on screen |
| Faces with a flat colour | 12% | 15% | Nearly everything is textured |
| Neutral grey ramp (palette 80 to 95) | 65% | 70% | Muted bodies; strong colour is rare, so it carries meaning |
| Team colour entries | 3.6% | 4.9% | A small area, but in one or two solid blocks |
| Brightness of tops, sides, undersides | 111, 77, 66 | 98, 74, 76 | Tops are painted about 1.3 to 1.4 times brighter than sides |

The engine explains the rest. A moving unit is drawn with no lighting, one model unit to one pixel, seen from above at a slant:
a point's height counts for half a pixel, its depth for a whole one. So the light must be painted on, and roofs, shoulders and backs are
most of what a player sees. Legs show mostly as movement.

## Rules

1. **Our own designs.** Take the stock unit's role, size and joints, never its shapes, markings or texture. Give each unit its own
   name, silhouette and colours. Don't trace a stock model or add detail to one. No game files in the repo.
2. **Silhouette first.** Judge it at actual size before adding detail. Aim for one main mass, two secondary masses and one odd feature.
3. **Nothing important under 2 units thick.** Thin parts break up or flicker. Gaps between masses need 2 units as well.
4. **Paint the light by direction.** Five steps, brightest facing up, a little brighter to the front. Never two neighbouring
   planes in the same step where an edge should read.
5. **Three values.** Light armour, middle-grey mechanics, near-black joints. The dark joints separate the masses.
6. **Team colour on top,** in one large block, 5 to 12% of the surface. Never only on the legs or belly.
7. **One accent colour,** under 3%, on the odd feature or at the extremities.
8. **Texture by size.** Under 2.5 square units: flat colour. Up to 16: a plain plate with a bright top edge. Larger: a seam and
   light grime. Keep noise low, since texels are picked, not blended.
9. **Chamfer the big edges.** The bevel catches its own light step, which is where most of the "high fidelity" look comes from.
10. **No bolts, rivets, studs or other small bright dots.** They read as spots. Detail comes from larger shapes in quiet tones.
11. **300 to 900 faces** for a small unit. Past that nothing shows.

## The slot's contract

Keep every piece name, parent and pivot, the muzzle position, the `ground` selection face, and the total height. The unit's script and
the game's sizes depend on them. Textured faces have four corners. Texture names start with `ns_`.

## Linnet

Light bot for the `armpw` slot. A bird-like body: a leaning keel hull with a team-coloured back, an eye slit under a brow, raked twin tail
plates with amber tips, an off-centre sensor, faceted gun pods and bird legs with splayed toes.

| Material | Palette start | Used for |
| --- | --- | --- |
| Bone | 65 | armour |
| Steel | 85 | barrels, axles, ankles |
| Dark | 90 | joints, recesses, fins |
| Amber | 195 | tail tips, pod markers, hocks |
| Glass | 129 | eye slit, sensor |

## Sharpening the stock units

`units/sharpen.py` takes the other route: it edits the units in your own game files. It closes open surfaces, rounds edges, lays raised
plates on large faces, refines textures and adds fittings of our own by rule: louvres, slots, joint drums, barrel bands and bores. Muzzle flashes are
replaced with a ragged burst of our own, white at the mouth through yellow to red at the tips. These are the same operations for every unit; no part is sculpted by hand. Its output is still Cavedog's work, so it goes to `dist/` (ignored by git) and must never be committed. Each player runs it on
their own files.

    uv run --no-project units/sharpen.py armpw    # prints the digest for btm-playtest --client-mod

## Working on a unit

    uv run --no-project units/linnet.py     # writes Linnet to dist/linnet; copy it into data/ to use it
    uv run --no-project units/serve.py      # compares sharpened units with the originals at http://127.0.0.1:8137

The viewer reads the original from your own game files while it runs and saves nothing of it. Add `?unit=NAME` for a unit other than `armpw`. Reload the page after a build. Then run it
in btm with `tools/pack.py`, as the README says: the viewer is close to the engine's drawing, not identical.
