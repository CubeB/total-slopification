# Total Slopification

An optional visual mod for [btm](https://github.com/ozgb/btm). It changes only what its own player sees: it is a *client mod*, so
it never touches the match, and players with and without it can play together.

Work in progress. Planned:

- **Effects** (`lua/`): muzzle flares, shockwaves, glow on everything bright, water caustics, waves on coastlines, 3D boat wakes.
- **Sharper units** (`data/`): high-fidelity replacement models and textures.

The effects need the `Fx` script API, which is being written on a btm branch and isn't in btm's `main` yet.

## Layout

| Path | What goes there |
| --- | --- |
| `mod.json` | name, version, settings |
| `lua/*.lua` | unsynced scripts (btm's `specs/lua.md`, section 4.10), loaded in name order |
| `data/` | files that replace the game's for this player, at the same paths: `data/objects3d/<unit>.3do` replaces that unit's model |
| `tools/pack.py` | packs all of it into btm's mod store and prints the mod's digest |

Unit definitions (`units/*.fbi`), unit scripts and maps can't be replaced by a client mod. Don't commit files of the original
game, or ones extracted from it: only work of our own.

## Playing it

    python tools/pack.py
    btm-playtest --client-mod <the digest it printed>

btm must be built with its `mods` feature.
