-- Lens flares: at the muzzles of big guns, at both ends of lasers and lightning, on explosions, nukes and the D-gun's ball. Many
-- and brief; the strongest are shown. Other scripts add theirs with Slopify.flare.
if not Paint.flare then return end

local MOST = 64           -- in a frame
local WIDE, COVERS = 250, .3          -- pixels: a flare that covers much of the view, and how much of its square is bright
local MUZZLE = 8          -- ticks that the flare of a shot lasts
local MAX_MUZZLES = 96
local NUKE = 2500         -- the damage of a missile that flares as it flies
local BLAST = 30          -- pixels: the size of an explosion that flares, at least, at level 0; at 100 nearly all do

local muzzles, nextMuzzle = {}, 0
local value = {}          -- how strong each of the frame's flares is, for choosing among them

local bright = {}         -- [weapon] = how strongly its shot flares in flight: nukes and the D-gun
local function inFlight(weapon)
  local b = bright[weapon]
  if not b then
    local d = WeaponDefs[weapon]
    b = 0
    if d then
      if d.name:upper():find("DISINT") then b = 1 elseif d.kind ~= 4 and not Slopify.isBeam(d) and d.damage >= NUKE then b = .8 end
    end
    bright[weapon] = b
  end
  return b
end

local function muzzleFlares(tick, size, strong)
  local fired, count = Slopify.fired()
  for i = 1, count do
    local f = fired[i]
    local power = Slopify.isBeam(f) and .55 or f.kind == 4 and Slopify.calibre(f.shot.weapon) or 0
    if power > 0 then
      nextMuzzle = nextMuzzle % MAX_MUZZLES + 1
      local m = muzzles[nextMuzzle] or {}
      muzzles[nextMuzzle] = m
      m.x, m.z, m.h, m.born, m.power = f.x, f.z, f.h, tick, power
      m.r, m.g, m.b = Slopify.colour(f.shot)
    end
  end
  for i = 1, #muzzles do
    local m = muzzles[i]
    local age = tick - m.born
    if age >= 0 and age < MUZZLE then
      local x, y = Slopify.screen(m.x, m.z, m.h)
      Slopify.flare(x, y, size * (.6 + m.power), strong * (.35 + .65 * m.power) * (1 - age / MUZZLE), m.r, m.g, m.b)
    end
  end
end

Slopify.on("draw", "lensflares", function()
  local tick = Slopify.tick
  local size, strong = Slop(85, 190), Slop(.9, 1.8)
  muzzleFlares(tick, size, strong)

  local shots, count = Slopify.shots()
  for i = 1, count do
    local s = shots[i]
    local kind = s.kind
    if kind == 0 or kind == 7 then
      -- where it hits
      local x, y = Slopify.screen(s.x, s.z, s.h)
      if Slopify.visible(x, y, 0) then
        local r, g, b = Slopify.colour(s)
        Slopify.flare(x, y, size * .7, strong * (.4 + .3 * Slopify.sway(tick, s.tick)), r, g, b)
      end
    else
      local power = inFlight(s.weapon)
      if power > 0 then
        local x, y = Slopify.screen(s.x, s.z, s.h)
        Slopify.flare(x, y, size * 1.6, strong * power * (.8 + .4 * Slopify.sway(tick, s.weapon)), 1, .75, .4)
      end
    end
  end

  local blasts, least = Slopify.blasts(), Slop(BLAST, 10)
  for i = 1, #blasts do
    local b = blasts[i]
    local age, life = tick - b.born, math.min(45, 20 + b.size * .12)
    if b.off == 0 and b.size >= least and not b.splash and age >= 0 and age < life then
      local x, y = b.sx, b.sy
      local power = math.min(1.4, .45 + b.size / 170) * (1 - age / life)
      Slopify.flare(x, y, size * (.6 + b.size / 130), strong * power, 1, .8, .5)
    end
  end
end)

Slopify.on("last", "lensflares", function()
  local X, Y, Size, Strong, R, G, B = Slopify.fx, Slopify.fy, Slopify.fsize, Slopify.fstrong, Slopify.fred, Slopify.fgreen, Slopify.fblue
  local n, wide = Slopify.flares, 0
  for i = 1, n do
    value[i] = Strong[i] * Size[i] * .15
    if Size[i] > WIDE then wide = wide + Strong[i] * Size[i] * Size[i] * COVERS end
  end
  local held = Slopify.steady("flares", wide / (Slopify.width * Slopify.height))
  local level, room = Slopify.cut(value, n, MOST)
  for i = 1, n do
    local l = math.min(63, math.floor(value[i]))
    if l == level then room = room - 1 end
    if l > level or l == level and room >= 0 then Paint.flare(X[i], Y[i], Size[i], Size[i] > WIDE and Strong[i] * held or Strong[i], R[i], G[i], B[i]) end
  end
end)
