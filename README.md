# Total Slopification

An optional visual mod for [btm](https://github.com/ozgb/btm). It changes only what its own player sees: it is a *client mod*, so
it never touches the match, and players with and without it can play together.

**It flashes, flickers and shakes the picture, a lot.** Don't play it if flashing light or a tilting view can harm you or make you
ill. The panel described below turns each effect down or off.

Work in progress:

- **Effects** (`lua/`): muzzle flares, shockwaves, glow on everything bright, light on the models, water caustics, waves on
  coastlines, 3D boat wakes, screen shake and tilt, gun smoke, footprints and tracks, shadows.
- **Sharper units** (`data/`): high-fidelity replacement models and textures.

The effects need btm's client scripts (ozgb/btm#378) and the `Fx` API on top of them, which is being written on a btm branch.
Neither is in btm's `main` yet.

## Slopification

A small `SLOP` tab in the bottom right corner of the battle view, or the key `;`, opens the panel. Its slider goes from 0 (very
slop) to 100 (extreme slop), and scales every effect: drag it, click on it, or turn the wheel over it. Below it is a switch
for each family of effects. Changes show at once, and btm keeps them for the next match. The view doesn't shake while the
panel is open.

## Layout

| Path | What goes there |
| --- | --- |
| `mod.json` | name, version, settings |
| `lua/*.lua` | client scripts (btm's `specs/client-lua.md`), loaded in name order into one Lua state. `00_common.lua` has the mod's callbacks, `01_scene.lua` all that is read of the match, `02_slop.lua` the level, `80_panel.lua` the panel |
| `data/` | files that replace the game's for this player, at the same paths: `data/objects3d/<unit>.3do` replaces that unit's model |
| `tools/test.lua` | tests the scripts with a fake btm: `lua tools/test.lua` (Lua 5.4), from this folder. Its parts run at once; `lua tools/test.lua N` runs one |
| `art/logo.png` | the word that replaces ANNIHILATION in the main menu's title, drawn by `tools/make_logo.py` |
| `tools/pack.py` | packs all of it into btm's mod store and prints the mod's digest |

Unit definitions (`units/*.fbi`), unit scripts and maps can't be replaced by a client mod. Don't commit files of the original
game, or ones extracted from it: only work of our own.

## The main menu

The menu's picture is the game's own art, so it isn't in this repository. `tools/pack.py` reads it from your copy of the game
(`--game DIR`, else `$TA_DIR`, else Steam's folder), changes the title to TOTAL SLOPIFICATION and puts the result only in your mod store. Don't
pass that store on. It needs Python's Pillow and numpy; without them or the game, the mod is packed with the game's own menu.

## Playing it

    python tools/pack.py
    btm-playtest --client-mod <the digest it printed>

btm must be built with its `mods` feature.

## Settings

Each family of effects can be switched off by the player. All are on by default. One that is off here isn't loaded, so the panel
can't switch it on.

| Setting | Effects | Script |
| --- | --- | --- |
| `flares` | a flash at the muzzle whenever a gun fires | `lua/10_flares.lua` |
| `shockwaves` | rings that bend the picture around explosions, and around muzzles | `lua/20_shockwaves.lua` |
| `glow` | bloom on everything bright, and the light of lasers, shots and explosions | `lua/30_glow.lua` |
| `water` | caustics, and waves that break on the coasts | `lua/40_water.lua` |
| `wakes` | the boats' trails | `lua/50_wakes.lua` |
| `shake` | explosions and big guns shake and tilt the view | `lua/60_shake.lua` |
| `smoke` | smoke from the barrels of big guns | `lua/62_smoke.lua` |
| `tracks` | footprints, and the tracks of treads and wheels | `lua/64_tracks.lua` |
| `shadows` | shadows from the shapes of the models | `lua/66_shadows.lua` |
| `slopification` | the slider's level, 0 to 100 (50), until the panel has kept one | `lua/02_slop.lua` |
| `panel_key` | the panel's key: `semicolon`, `quote` or `none` | `lua/80_panel.lua` |

Give `--client-setting <digest>:<setting>=0` for each one to switch off (`1` is on), with the digest given to `--client-mod`:

    btm-playtest --client-mod <digest> --client-setting <digest>:wakes=0 --client-setting <digest>:glow=0

The digest changes whenever a file of the mod does. Finer tuning is in the numbers at the head of each script.
