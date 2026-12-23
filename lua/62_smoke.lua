-- Smoke: a big gun's shot blows a jet of smoke out of the barrel, and then thin wisps rise from it for a second or two.
--
-- A shot is one record, made as it is fired. Its puffs are worked out from their age alone, at places on the map, so they stay
-- behind when the unit drives on.
if not Fx.puffs then return end

local MAX_SHOTS = 96      -- smoking at once; the oldest give way
local MAX_PUFFS = 560     -- in a frame, of the 2048 there may be; the newest shots come first
local JET_LIFE = 26       -- ticks
local WISP_LIFE = 48
local WAIT = 3            -- ticks a shot has to show which way it flies

local smoking, nextShot = {}, 0
local waiting = {}        -- shots whose direction isn't known yet

local function look(tick)
  local shots, count = Slopify.shots()
  for i = #waiting, 1, -1 do
    local w = waiting[i]
    for k = 1, count do
      local s = shots[k]
      if s.tick == w.spawn and s.weapon == w.weapon and s.sx == w.sx and s.sz == w.sz then
        local dx, dz, dh = s.x - s.sx, s.z - s.sz, s.h - s.sh
        local d = math.sqrt(dx * dx + dz * dz + dh * dh)
        if d > 3 then w.dx, w.dz, w.dh = dx / d, dz / d, dh / d end
        break
      end
    end
    if w.dx or tick - w.born > WAIT or tick < w.born then
      w.dx, w.dz, w.dh = w.dx or 0, w.dz or 0, w.dh or 0
      table.remove(waiting, i)
    end
  end
end

local function collect(tick)
  local fired, count = Slopify.fired()
  for i = 1, count do
    local f = fired[i]
    local size = f.kind == 4 and Slopify.calibre(f.shot.weapon) or 0
    if size > 0 then
      nextShot = nextShot % MAX_SHOTS + 1
      local old = smoking[nextShot]
      for k = #waiting, 1, -1 do if waiting[k] == old then table.remove(waiting, k) end end
      local s = {x = f.x, z = f.z, h = f.h, born = tick, size = size, seed = math.random(1, 4096), spawn = f.shot.tick,
        weapon = f.shot.weapon, sx = f.shot.sx, sz = f.shot.sz}
      smoking[nextShot] = s
      waiting[#waiting + 1] = s
    end
  end
  look(tick)
end

-- The frame's puffs, as Fx.puffs takes them.
local puffs, list = 0, {}
local X, Y, H, Radius, Alpha, Grey, Blue, Seed = {}, {}, {}, {}, {}, {}, {}, {}
local function puff(x, z, h, radius, alpha, grey, seed)
  if puffs == MAX_PUFFS or alpha < .01 then return end
  local sx, sy = Slopify.screen(x, z, h)
  if not Slopify.visible(sx, sy, radius) then return end
  local n = puffs + 1
  puffs = n
  X[n], Y[n], H[n], Radius[n], Alpha[n], Grey[n], Blue[n], Seed[n] = sx, sy, h, radius, math.min(1, alpha), grey, grey * .97, seed
end

local function smoke(s, tick, jets, wisps, thick, wide)
  local age, size, seed = tick - s.born, s.size, s.seed
  local grow = wide * (.5 + size)
  if s.dx and age < JET_LIFE then
    local t = age / JET_LIFE
    local way = (14 + 46 * size) * wide * (1 - math.exp(-age * .22))      -- fast out of the barrel, then slowing
    for i = 1, jets do
      local part = i / jets
      local side = (Slopify.noise(seed, i) - .5) * way * .35 * part
      puff(s.x + s.dx * way * part - s.dz * side, s.z + s.dz * way * part + s.dx * side, s.h + s.dh * way * part + age * .25,
        (3 + 7 * part + 9 * t) * grow, .55 * thick * (1 - t) ^ 1.5, .78 - .2 * part, seed + i)
    end
  end
  for i = 1, wisps do
    local old = age - 4 - i * 40 // wisps      -- they leave the barrel one after another
    if old >= 0 and old < WISP_LIFE then
      local t = old / WISP_LIFE
      local sway = math.sin(old * .13 + seed + i) * 3 * t
      puff(s.x + sway + old * .12, s.z + (Slopify.noise(seed, i + 40) - .5) * 5 * t, s.h + old * .7, (2 + 9 * t) * grow,
        .32 * thick * math.min(1, old / 5) * (1 - t) ^ 1.3, .82, seed + 64 + i)
    end
  end
end

Slopify.on("frame", "smoke", function() collect(Slopify.tick) end)

Slopify.on("build", "smoke", function()
  if not Slopify.stale(list, 1, 0) then return end
  local tick = Slopify.tick
  puffs = 0
  local jets, wisps = math.floor(Slop(4, 11)), math.floor(Slop(4, 12))
  local thick, wide = Slop(.7, 1.5), Slop(.75, 1.7)
  local last = 4 + 40 + WISP_LIFE
  for i = 0, #smoking - 1 do
    local s = smoking[(nextShot - 1 - i) % #smoking + 1]
    local age = tick - s.born
    if age >= 0 and age < last then smoke(s, tick, jets, wisps, thick, wide) end
  end
end)

Slopify.on("draw", "smoke", function()
  if puffs == 0 then return end
  Slopify.shift(list, puffs, X, Y)
  Fx.puffs(X, Y, H, Radius, Alpha, Grey, Grey, Blue, Seed, Slopify.room("puffs", puffs))
end)
