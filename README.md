<div align="center">

<img src="art/banner.png" alt="TOTAL SLOPIFICATION" width="640">

**Total Annihilation had 1997's finest explosions. It was not enough.**

A gloriously unnecessary visual mod for [btm](https://github.com/ozgb/btm).

</div>

> [!WARNING]
> **Flashes, shakes and tilts the picture, a lot.** Don't play it if that can harm you. Every effect has an off switch.

> [!IMPORTANT]
> **Not playable yet:** it needs btm changes that aren't released ([ozgb/btm#378](https://github.com/ozgb/btm/pull/378) and an effects
> API on top), and your own copy of Total Annihilation.

## Features

| | |
| --- | --- |
| **Guns** | Muzzle flares on everything. Smoking barrels. Lasers that actually glow. |
| **Explosions** | Shockwaves that bend the world. Screen shake *and* tilt. Red-hot flying wreckage\*. |
| **Orbital commanders\*** | They fall from the sky on fire, leave a crater and flatten the trees. |
| **Water** | Dense caustics, breaking waves, 3D wakes, ship shadows on the real sea floor\*. |
| **Light** | Blasts and lasers light up the 3D models. True shadows. Lens flares\* on *everything*. |
| **Ground** | Footprints, tank treads, tyre tracks. |
| **Sharpness\*** | High-fidelity models, full-resolution units, no anti-aliasing. |
| **Slopification** | One slider. **0** is very slop. **100** is extreme slop. There is no "tasteful". |

\* Still being built. The rest runs in our test builds.

It's all **only on your screen**: no advantage, no desync, and your opponent doesn't need it.

Press `;` or click the `SLOP` tab in a match for the slider and a switch for each effect.

<details>
<summary><b>Building and settings</b></summary>

    python tools/pack.py                          # prints the mod's digest
    btm-playtest --client-mod <digest> --size native --fullscreen

- btm must be built with its `mods` feature.
- To leave an effect out, add `--client-setting <digest>:<name>=0`. Names: `flares`, `shockwaves`, `glow`, `water`, `wakes`, `shake`,
  `smoke`, `tracks`, `shadows`, `wreckage`, `drop`, `lensflares`, `crisp`.
- `slopification` (0 to 100) sets the first level, and `panel_key` (`semicolon`, `quote`, `none`) the panel's key.
- The menu's new title is made from your own copy of the game (`--game DIR` or `$TA_DIR` if it isn't in Steam's folder; needs Pillow and
  numpy). Don't share your mod store: it then holds the game's art.

</details>

<details>
<summary><b>Working on it</b></summary>

| Path | |
| --- | --- |
| `lua/` | the effects, one script each; tune them by the numbers at the top |
| `data/` | files that replace the game's, at the same paths: `data/objects3d/<unit>.3do` is that unit's model |
| `tools/test.lua` | the tests: `lua tools/test.lua` (Lua 5.4) |
| `tools/make_logo.py` | draws the title art in `art/` |

Commit only your own work, never files of the original game or anything extracted from it.

</details>

*A fan project, not affiliated with the owners of Total Annihilation. It contains none of the game's files.*
