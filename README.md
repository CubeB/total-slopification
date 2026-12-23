<div align="center">

<img src="art/logo.png" alt="SLOPIFICATION, in plated metal letters with a lens flare on the last one" width="640">

# TOTAL SLOPIFICATION

### Total Annihilation had 1997's finest explosions. We have decided that was *not enough*.

**MORE GLOW. MORE FLARES. MORE CAUSTICS. MORE SLOP.**

A gloriously unnecessary visual mod for [btm](https://github.com/ozgb/btm), the open re-implementation of Total Annihilation.

</div>

> [!WARNING]
> **This mod flashes, flickers, shakes and tilts the picture. A LOT.** Don't play it if flashing light or a moving view can harm you or
> make you ill. Every effect has its own off switch.

> [!IMPORTANT]
> **Work in progress: you can't just download and play it yet.** The effects need changes to btm that aren't released. See
> [What works today](#-what-works-today).

---

## 💥 THE FEATURES

### 🔫 GUNS THAT KNOW THEY ARE GUNS
- **Muzzle flares** on every gun, of every kind, every single time it fires.
- **Barrel smoke** curling out of the big cannons after each shot, like they've just said something cool.
- **Glowing lasers.** They're lasers. They should *glow*. Now they glow.
- **Bloom on everything bright:** shells, flames, explosions, lightning, nanolathe spray.

### 🌋 EXPLOSIONS THAT NEED A PERMIT
- **Shockwaves** that visibly bend the world as they roll through it.
- **Screen shake AND screen tilt.** The battlefield doesn't just rumble. It *leans*.
- **Flying wreckage.** Units and buildings burst into tumbling, bouncing, red-hot scrap that trails smoke.
- **Craters**, scorched and smoking.

### ☄️ ORBITAL COMMANDER DELIVERY
Your commander no longer just *stands there* when a match begins. They **FALL OUT OF THE SKY ON FIRE**, hit the ground like a meteor, punch
a crater into the map, flatten the nearby trees one by one with the shockwave, and get straight to work.

### 🌊 WATER SO GOOD YOU'LL FORGET THE WAR
- **Caustics** dancing over every bit of water: small, dense, shimmering.
- **Waves** that roll in and break on the coastlines.
- **3D wakes** that spread and foam behind every boat.
- **Sea floor shadows:** ships cast their outline down through the water onto the *actual sea bed*, further and softer the deeper it is.

### 💡 LIGHT. REAL LIGHT. ON A GAME FROM 1997.
- **Explosions, shots and lasers light up the 3D models**, plate by plate, from the right direction.
- **Proper shadows** cast from the units' true shapes, turrets, barrels and all.
- **Lens flares.** On big guns. On lasers. On explosions. On nukes. On the D-gun. On the *main menu*.

### 👣 THE GROUND REMEMBERS
- **Footprints**, left and right in turn, behind every kbot.
- **Tank treads** and **tyre tracks** across the dirt.

### 🔍 SHARPER THAN IT HAS ANY RIGHT TO BE
- **High-fidelity unit models**, made by hand-picked artisans and an alarming amount of AI.
- **Full-resolution units**, drawn with every pixel your screen has.
- **Crisp pixels:** anti-aliasing removed on purpose. Edges you could shave with.

### 🎚️ THE SLOPIFICATION SLIDER
One slider, right there in the match. Drag it and the whole war changes.

| Level | What you get |
| ---: | --- |
| **0** | Very slop |
| **50** | Extremely irresponsible slop |
| **100** | **EXTREME SLOP.** Is that a battle or a supernova? Yes. |

There is no setting for "tasteful". There are switches for each effect, though, if you must.

### 🤝 AND IT'S FAIR
All of this is **only on your screen**. The match itself is never touched: no advantage, no desync, and your opponent doesn't need the mod.
They'll just wonder why you keep shouting.

---

## 🚦 What works today

| | Features |
| --- | --- |
| ✅ **Running in our test builds** | muzzle flares, barrel smoke, glow, lit models, shadows, shockwaves, shake and tilt, caustics, coast waves, wakes, footprints and tracks, the slider, the main menu's title |
| 🔧 **Being finished** | the commander's drop, falling trees, craters, flying wreckage, lens flares, crisp pixels |
| 📋 **Next** | sea floor shadows, full-resolution units, high-fidelity models |

The effects need btm's client scripts ([ozgb/btm#378](https://github.com/ozgb/btm/pull/378)) and an effects API on top of them, on a btm
branch that isn't published. Neither is in btm's `main` yet. You also need your own copy of Total Annihilation.

---

## 🎚️ How the slider works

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

btm must be built with its `mods` feature. For the sharpest picture add `--size native --fullscreen`: one pixel of the frame is then one
pixel of the screen.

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
| `wreckage` | units and buildings fly to pieces when they die, and large explosions throw up earth | `lua/70_wreckage.lua` |
| `drop` | as a match begins the commanders fall from the sky, leave craters and fell the trees around them | `lua/72_drop.lua` |
| `lensflares` | lens flares on big guns, lasers, explosions, nukes and the D-gun | `lua/88_lensflares.lua` |
| `crisp` | crisp pixels: no anti-aliasing on units and terrain, at any level | `lua/67_crisp.lua` |
| `slopification` | the slider's level, 0 to 100 (50), until the panel has kept one | `lua/02_slop.lua` |
| `panel_key` | the panel's key: `semicolon`, `quote` or `none` | `lua/80_panel.lua` |

Give `--client-setting <digest>:<setting>=0` for each one to switch off (`1` is on), with the digest given to `--client-mod`:

    btm-playtest --client-mod <digest> --client-setting <digest>:wakes=0 --client-setting <digest>:glow=0

The digest changes whenever a file of the mod does. Finer tuning is in the numbers at the head of each script.

---

<div align="center">

*A fan project. Not affiliated with or endorsed by the owners of Total Annihilation. It contains none of the game's files.*

**Slop responsibly.**

</div>
