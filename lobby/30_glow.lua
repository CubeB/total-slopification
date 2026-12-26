-- Glow: everything that gives light blooms (shots, nanolathe spray, flames, explosions), and shots, beams and explosions light
-- up what is around them.
local BLOOM_CROWD = 150   -- with this many shots in sight the bloom is half as strong
local BEAM_STEP = .25     -- between the lights of a beam, in parts of their radius: close enough to melt into one
local BEAM_RADIUS = 45    -- of each of them, before the slop
local BEAM_WIDEST = 110
local SHORT = 14          -- the radius for a beam of no length; it grows by .45 of the length, up to BEAM_RADIUS
local BEAM_LIGHTS = 560   -- for all beams together: with more, all their lights move apart alike, and widen to still meet
local BEAM_ROW = 48       -- a row of them is as bright as its lights in this many pixels, over their radius
local BEAM_END = 1.7      -- how much brighter the muzzle and the point where it hits are
local MAX_RADIUS = 900
local CROWD = 120         -- with more explosions their colours don't come apart, which takes three lights for each
-- The radius of a travelling shot's light by kind; 0 for a beam or lightning, lit along its length, and for a bomb, which is dark.
local SIZE = {[0] = 0, 34, 40, 38, 30, 36, 0, 0}

local beams, X, Y, DX, DY, Length = {}, {}, {}, {}, {}, {}

local function lightBeams(shots, count, tick)
  local n, total = 0, 0
  local left, top, right, bottom, ox, oy = Slopify.edges()
  left, top, right, bottom = left - BEAM_WIDEST, top - BEAM_WIDEST, right + BEAM_WIDEST, bottom + BEAM_WIDEST
  for i = 1, count do
    local s = shots[i]
    local kind = s.kind
    if kind == 0 or kind == 7 then
      local ax, ay = ox + s.sx, oy + s.sz - s.sh / 2
      local dx, dy = ox + s.x - ax, oy + s.z - s.h / 2 - ay
      local length = math.sqrt(dx * dx + dy * dy)
      local mx, my, half = ax + dx / 2, ay + dy / 2, length / 2
      if mx + half > left and mx - half < right and my + half > top and my - half < bottom then
        n = n + 1
        beams[n], X[n], Y[n], DX[n], DY[n], Length[n] = s, ax, ay, dx, dy, length
        total = total + length
      end
    end
  end
  if n == 0 then return end
  local widest = BEAM_RADIUS * Slop(1, 1.9)
  local crowd = total / math.max(40, BEAM_LIGHTS - 2 * n)        -- the pixels between lights that there are enough lights for
  local light = Slop(.38, .8)                           -- at any point they add up to about 2.7 times this
  for i = 1, n do
    local s = beams[i]
    local bright, length = light, Length[i]
    -- A short beam has narrow lights, and dimmer ones: else they would melt into a disc, wider than it is long.
    local radius = math.min(widest, SHORT + .45 * length)
    bright = bright * math.min(1, .5 + .25 * length / radius)
    local wideEnd = 1 + .3 * math.min(1, length / (4 * radius))
    local step = math.max(radius * BEAM_STEP, crowd)
    local crowded = step > radius * BEAM_STEP
    radius = math.min(BEAM_WIDEST, math.max(radius, step * 2.5))
    local weight = radius / BEAM_ROW
    local endWeight = crowded and weight or .6          -- less than it is: the ends of a lone beam shall stand out
    if s.kind == 7 then bright = bright * (.6 + 1.4 * Slopify.noise(tick, s.tick * 31 + math.floor(s.sx))) end
    local r, g, b = Slopify.colour(s)
    r, g, b = r * bright, g * bright, b * bright
    local pieces = length // step + 1
    Slopify.lightRow(X[i], Y[i], s.sh, DX[i], DY[i], s.h - s.sh, pieces, radius, r, g, b, weight, wideEnd, BEAM_END, endWeight)
  end
end

local function blast(b, tick, bright, wide, split)
  local size = b.size
  local life = math.min(50, 10 + size * .12)
  local age = tick - b.born
  if b.splash or size < 6 or age < 0 or age >= life then return end
  local t = age / life
  if b.off >= MAX_RADIUS * 2 or b.off >= (18 + size * 1.4) * wide * 2 then return end      -- its light doesn't reach the view
  bright = bright * math.min(1, .45 + size / 300) * (1 - t) ^ 2
  local x, y = b.sx, b.sy
  local h = b.h + size * .15         -- the middle of the fireball, over the place it burst at
  local radius = math.min(MAX_RADIUS, (18 + size * (.9 + .5 * t)) * wide)
  -- from yellow to a dull red: white light would bleach the hulls
  local red, green, blue = Slopify.wild(1, .64 - .34 * t, .24 - .2 * t, b.x + b.z)
  if split <= 0 then return Slopify.light(x, y, radius, red * bright, green * bright, blue * bright, h) end
  -- its colours come apart
  local d = split * radius * (.3 + t)
  Slopify.light(x - d, y, radius, red * bright, 0, 0, h)
  Slopify.light(x, y, radius, 0, green * bright, 0, h)
  Slopify.light(x + d, y, radius, 0, 0, blue * bright, h)
end

Slopify.on("draw", "glow", function()
  local tick = Slopify.tick
  local shots, count = Slopify.shots()
  Paint.glow(Slop(1.3, 3.8) / (1 + count / BLOOM_CROWD), Slop(14, 54))

  lightBeams(shots, count, tick)
  local light, wide = Slop(.55, 1.3), Slop(1.35, 3)
  local left, top, right, bottom, ox, oy = Slopify.edges()
  for i = 1, count do
    local s = shots[i]
    local size = SIZE[s.kind] or 0
    if size > 0 then
      local x, y, reach = ox + s.x, oy + s.z - s.h / 2, size * wide
      if x + reach > left and x - reach < right and y + reach > top and y - reach < bottom then
        local r, g, b = Slopify.colour(s)
        r, g, b = Slopify.wild(r, g, b, s.weapon + 1)
        local bright = light * (.85 + .3 * Slopify.noise(tick, s.tick * 31 + math.floor(s.sx)))
        Slopify.light(x, y, reach, r * bright, g * bright, b * bright, s.h)
      end
    end
  end

  local blasts = Slopify.blasts()
  local bright, spread, split = Slop(.7, 2.2), Slop(1.1, 2.3), Slop(-.25, .2)
  if #blasts > CROWD then split = 0 end
  for i = 1, #blasts do blast(blasts[i], tick, bright, spread, split) end
end)
