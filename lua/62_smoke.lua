-- Smoke: a big gun's shot blows a jet of smoke out of the barrel, and then thin wisps rise from it for a second or two.
--
-- A shot is one record, made as it is fired. Its puffs are worked out from their age alone, at places on the map, so they stay
-- behind when the unit drives on.
if not Paint.puffs then return end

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
      local s = {x = f.x, z = f.z, h = f.h, born = tick, size = size, seed = math.random(1, 4096), chance = {}, spawn = f.shot.tick,
        weapon = f.shot.weapon, sx = f.shot.sx, sz = f.shot.sz}
      smoking[nextShot] = s
      waiting[#waiting + 1] = s
    end
  end
  look(tick)
end

-- What depends on the age alone: how far a jet has got and how much is left of it, and how much there is of a wisp.
local Way, Left, Wisp = {}, {}, {}
for age = 0, JET_LIFE - 1 do Way[age], Left[age] = 1 - math.exp(-age * .22), (1 - age / JET_LIFE) ^ 1.5 end
for age = 0, WISP_LIFE - 1 do Wisp[age] = math.min(1, age / 5) * (1 - age / WISP_LIFE) ^ 1.3 end

-- The frame's puffs, as Paint.puffs takes them.
local puffs, list = 0, {}
local X, Y, H, Radius, Alpha, Grey, Blue, Seed = {}, {}, {}, {}, {}, {}, {}, {}
local FAINT = .01

local function smoke(s, tick, jets, wisps, thick, wide)
  local left, top, right, bottom, ox, oy = Slopify.edges()
  local age, size, seed = tick - s.born, s.size, s.seed
  local grow, x, y, n = wide * (.5 + size), ox + s.x, oy + s.z - s.h / 2, puffs
  local reach = (14 + 46 * size) * wide + 20 * grow
  if x + reach < left or x - reach > right or y + reach < top or y - reach > bottom then return end
  local chance = s.chance            -- of each of its puffs, the same at every age
  if s.dx and age < JET_LIFE then
    local t = age / JET_LIFE
    local way = (14 + 46 * size) * wide * Way[age]                 -- fast out of the barrel, then slowing
    local dx, dz, dh, alpha = s.dx, s.dz, s.dh, math.min(1, .55 * thick * Left[age])
    for i = 1, alpha >= FAINT and jets or 0 do
      local part = i / jets
      local c = chance[i]
      if not c then
        c = (Slopify.noise(seed, i) - .5) * .35
        chance[i] = c
      end
      local far = way * part
      local side, h, radius = c * far, s.h + dh * far + age * .25, (3 + 7 * part + 9 * t) * grow
      local px, py = ox + s.x + dx * far - dz * side, oy + s.z + dz * far + dx * side - h / 2
      if px + radius > left and px - radius < right and py + radius > top and py - radius < bottom and n < MAX_PUFFS then
        n = n + 1
        local grey = .78 - .2 * part
        X[n], Y[n], H[n], Radius[n], Alpha[n], Grey[n], Blue[n], Seed[n] = px, py, h, radius, alpha, grey, grey * .97, seed + i
      end
    end
  end
  local sin = math.sin
  for i = 1, wisps do
    local old = age - 4 - i * 40 // wisps      -- they leave the barrel one after another
    if old >= 0 and old < WISP_LIFE then
      local t, alpha = old / WISP_LIFE, .32 * thick * Wisp[old]
      if alpha >= FAINT and n < MAX_PUFFS then
        local c = chance[-i]
        if not c then
          c = (Slopify.noise(seed, i + 40) - .5) * 5
          chance[-i] = c
        end
        local h, radius = s.h + old * .7, (2 + 9 * t) * grow
        local px, py = x + sin(old * .13 + seed + i) * 3 * t + old * .12, oy + s.z + c * t - h / 2
        if px + radius > left and px - radius < right and py + radius > top and py - radius < bottom then
          n = n + 1
          X[n], Y[n], H[n], Radius[n], Alpha[n], Grey[n], Blue[n], Seed[n] = px, py, h, radius, alpha < 1 and alpha or 1, .82, .82 * .97, seed + 64 + i
        end
      end
    end
  end
  puffs = n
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
  Paint.puffs(X, Y, H, Radius, Alpha, Grey, Grey, Blue, Seed, Slopify.room("puffs", puffs))
end)
