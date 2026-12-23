-- Shockwaves: rings that bend the picture run out from explosions, and from the muzzles of guns, of more kinds the more slop.
local MAX_MUZZLES = 200   -- muzzle rings alive at once; the oldest give way
local CROWD = 120         -- with more explosions none has a second ring: there is no room for them
local SPLASH = .5         -- how much of its strength a splash of water has
-- The level from which the shots of each kind make a ring as they are fired. At 0 only shells do.
local FROM = {[0] = 70, 45, 0, 45, 0, 85, 101, 20}
local MUZZLE_LIFE = 9     -- ticks

local count = 0
local X, Y, Radius, Width, Strength = {}, {}, {}, {}, {}
local muzzles, nextMuzzle = {}, 0

local function ring(x, y, age, life, reach, width, strength)
  if age < 0 or age >= life then return end
  local t = age / life
  strength = strength * (1 - t) ^ 1.5
  if strength < .25 then return end
  local radius = 6 + reach * (1 - (1 - t) ^ 2)          -- fast at first, then slowing
  if not Nano.visible(x, y, radius + width) then return end
  count = count + 1
  X[count], Y[count], Radius[count], Width[count], Strength[count] = x, y, radius, width * (.6 + .8 * t), strength
end

local function explosions(tick)
  local smallest, huge = Slop(30, 8), Slop(140, 45)     -- sizes in pixels: with a ring at all, and with more than one
  local more = math.floor(Slop(1, 3.5))                 -- rings that follow a huge one's first
  local far, most = Slop(1.5, 3), Slop(560, 1000)
  local strong, strongest = Slop(1, 2.6), Slop(18, 52)
  local blasts = Nano.blasts()
  if #blasts > CROWD then more = 0 end
  for i = 1, #blasts do
    local b = blasts[i]
    local size, age = b.size, tick - b.born
    if size >= smallest and not b.late and age < 70 then
      local x, y = Nano.screen(b.x, b.z, b.h)
      local reach = math.min(most, size * far)
      local life = math.min(36, 9 + size * .07)
      local strength = math.min(strongest, (2.5 + size * .06) * strong) * (b.splash and SPLASH or 1)
      ring(x, y, age, life, reach, 8 + size * .12, strength)
      if size >= huge then
        for k = 1, more do ring(x, y, age - 5 * k, life * 1.4, reach * (1 + .2 * k), 14 + size * .2, strength * .65 ^ k) end
      end
    end
  end
end

local function guns(tick)
  local fired, n = Nano.fired()
  for i = 1, n do
    local f = fired[i]
    if Nano.level >= (FROM[f.kind] or 101) then
      nextMuzzle = nextMuzzle % MAX_MUZZLES + 1
      local m = muzzles[nextMuzzle] or {}
      muzzles[nextMuzzle] = m
      m.x, m.z, m.h, m.born = f.x, f.z, f.h, tick
    end
  end
  local reach, strength = Slop(36, 130), Slop(3, 16)
  for i = 1, #muzzles do
    local m = muzzles[i]
    if tick - m.born < MUZZLE_LIFE then
      local x, y = Nano.screen(m.x, m.z, m.h)
      ring(x, y, tick - m.born, MUZZLE_LIFE, reach, 10, strength)
    end
  end
end

Nano.on("draw", "shockwaves", function()
  count = 0
  explosions(Nano.tick)
  guns(Nano.tick)
  local most = math.floor(Slop(40, 60))                 -- of the 64 a frame may have
  local level, room = Nano.cut(Strength, count, most)
  for i = 1, count do
    local l = math.min(63, math.floor(Strength[i]))
    if l == level then room = room - 1 end
    if l > level or l == level and room >= 0 then Fx.ring(X[i], Y[i], Radius[i], Width[i], Strength[i]) end
  end
end)
