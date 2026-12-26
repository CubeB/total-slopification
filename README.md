<div align="center">

<img src="art/banner.png" alt="TOTAL SLOPIFICATION" width="640">

**Total Annihilation had 1997's finest explosions. It was not enough.**

An unnecessary visual mod for [btm](https://github.com/ozgb/btm).

</div>

> [!WARNING]
> **Flashes, shakes and tilts the picture, a lot.** Don't play it if that can harm you. Every effect has an off switch.

> [!IMPORTANT]
> **Needs [btm 0.5.0](https://github.com/ozgb/btm/releases) or later** with its settings **GPU renderer** and **Mod shaders** turned on, and
> your own copy of Total Annihilation. On btm 0.2.0 to 0.4.1, or without these settings, it runs with a plainer look, drawn in dots.

## Features

| | |
| --- | --- |
| **Guns** | Muzzle flares on everything. Smoking barrels. Lasers that actually glow. Bouncing shell casings. |
| **Explosions** | Shockwaves that bend the world. Screen shake *and* tilt. Red-hot flying wreckage. |
| **Nukes** | A blinding flash, a towering mushroom cloud, falling ash. |
| **Orbital commanders** | They fall from the sky on fire, leave a crater and flatten the trees. |
| **Hitmarkers** | Yes, those. Yes, with the sound. |
| **Combo counter** | DOUBLE KILL. OH BABY A TRIPLE! MEGA SLOP. **TOTAL SLOPIFICATION.** |
| **Water** | Dense caustics, breaking waves, 3D wakes, ship shadows on the real sea floor. |
| **Light** | Blasts and lasers light up the 3D models. True shadows. Lens flares on *everything*. |
| **Air** | Heat haze. Jet trails. Planes that are shot down spin into the ground in flames. |
| **Ground** | Footprints, tank treads, tyre tracks. Scorched battlefields. Trees and grass that sway and flinch. |
| **Nanolathe overdrive** | Buildings appear as glowing holograms. |
| **Sharpness** | High-fidelity models, full-resolution units, no anti-aliasing. |
| **Slopification** | One slider. **0** is very slop. **100** is extreme slop. There is no "tasteful". Keep dragging and there is a **101**. |

It's all **only on your screen**: no advantage, no desync, and your opponent doesn't need it. It gives no orders and changes nothing in the match.

**In dots**, on an older btm or without the settings, light and smoke are drawn in dots of the game's own colours, and shockwaves are rings.
True shadows and bent air are missing. How much more is depends on the version: btm 0.2.0 also lacks the mod's own sounds, trees that sway
or fall, full-resolution units, the picture's tilt, and keeping your slop level for the next match.

Press `;` or click the `SLOP` tab in a match for the slider and a switch for each effect.

## In btm-lobby

[`lobby/mod.json`](lobby/mod.json) is the mod as [btm-lobby](https://github.com/ozgb/btm-lobby) reads it, with its shaders and every file it
needs beside it. Lobby 0.4.1 and older refuse any mod with shaders, so it needs a later one that takes them. When the host adds the mod to
a room, every player in the room gets it.

<details>
<summary><b>Building and settings</b></summary>

    python tools/pack.py                          # prints the mod's digest
    btm-playtest --client-mod <digest>

- `python tools/pack.py --shaders` packs it with its shaders (`shaders/`), for smooth light and shadows, smoke, water, tracks and bent air. That
  is for btm 0.5.0 or later, started with `--gpu-renderer --mod-shaders`. Every older btm refuses that pack. The shaders do less when the graphics card needs too long for them, and
  where one of them doesn't run, the dots are back.
- `python tools/pack.py --lobby` writes `lobby/` again. Change the version in `mod.json` first, and commit the folder with the change it is for.
- On a btm with `--hd-units`, that draws units with the screen's own pixels when the game is shown at twice its size or more: `960x540` for a 1080p screen.
- To leave an effect out, add `--client-setting <digest>:<name>=0`. Names: `flares`, `shockwaves`, `glow`, `water`, `wakes`, `shake`,
  `smoke`, `tracks`, `shadows`, `wreckage`, `drop`, `lensflares`, `crisp`, `hitmarkers`, `combo`, `scorch`, `casings`, `jets`, `nuke`,
  `haze`, `nature`, `nanolathe`, `sounds`.
- `slopification` (0 to 101) sets the first level, and `panel_key` (`semicolon`, `quote`, `none`) the panel's key.
- The menu's new title is made from your own copy of the game (`--game DIR` or `$TA_DIR` if it isn't in Steam's folder; needs Pillow and
  numpy). Don't share your mod store: it then holds the game's art.

</details>

<details>
<summary><b>High-fidelity units</b></summary>

Made from your own copy of the game, for all 278 units. They hold the game's art, so keep them to yourself.

    python units/sharpen.py --all --game "GAME"   # a mod of its own: prints a second digest for --client-mod
    python units/serve.py --game "GAME"           # compare with the originals at http://127.0.0.1:8137

</details>

<details>
<summary><b>Working on it</b></summary>

| Path | |
| --- | --- |
| `lua/` | the effects, one script each; tune them by the numbers at the top |
| `lua/01_stock.lua` | works out what btm 0.2.0 doesn't tell: hits, deaths, blasts, what flies |
| `lua/03_paint.lua`, `lua/04_shaders.lua` | how the effects get on the screen: in dots, or by the shaders |
| `lua/05_models.lua` | reads a unit's model from the game, to draw what is left of an aircraft |
| `shaders/` | the shaders, one file for each step; `steps.json` has their order and their pictures, and `shaders/lib/` what they share |
| `lobby/` | the packed mod for btm-lobby, written by `tools/pack.py --lobby`; only its `README.md` is written by hand |
| `data/` | files that replace the game's, at the same paths: `data/objects3d/<unit>.3do` is that unit's model |
| `units/` | the unit sharpener, its viewer, and each unit's own fittings in `units/details/`; see `units/STYLE.md` |
| `tools/test.lua` | the tests: `lua tools/test.lua` (Lua 5.4) |
| `tools/tests/` | tests of single effects, run by `tools/test.lua` |
| `tools/make_combo.py`, `tools/make_sounds.py` | make the combo counter's lettering and the sounds |
| `tools/convert_sound.py` | turns your own recording into the hitmarker or the triple kill's shout |
| `tools/make_logo.py` | draws the title art in `art/` |

Commit only your own work, never files of the original game or anything extracted from it.

</details>

*A fan project, not affiliated with the owners of Total Annihilation. It contains none of the game's files.*
