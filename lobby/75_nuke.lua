-- Nuke overhaul: a nuclear missile, a commander's end or any other giant blast has one blinding flash, rings that run out over the
-- ground, a wall of dust, and a mushroom cloud that rolls up, glows, cools and drifts off while embers and then ash come down.
--
-- A cloud's puffs are worked out from its age alone, at places on the map. The view is from above, where a cap would hide its own
-- stem: so the cloud is flat, only DEPTH as deep as it is wide, and stands up the screen, where a height shows as half of it.
local N = Slopify
if not Paint.puffs then return end

local GIANT = 170         -- pixels: the size of an explosion's picture that makes a cloud; a commander's gets to 250
local NEAR, SOON = 220, 45      -- a second one this near and this soon belongs to the first
local MOST = 5            -- clouds at once; the oldest gives way
local MAX_PUFFS = 440     -- of all of them, in a frame
local DEPTH = .42
local LEAST = .85         -- the size of the smallest cloud; one of a picture of 550 pixels or more is 1.4
local HEIGHT = 640        -- how high the middle of its cap gets, before the slop
local CAP = 205           -- pixels from the middle of its cap to its top, before the slop
local RISE = 52           -- ticks in which it gets up to two thirds of its height
local DUST_LIFE = 105     -- ticks
local WAIT = 22           -- ticks that its flash may come late
local SWELL = 7           -- ticks in which the flash grows
local CROWD = 150         -- explosions
local AREA = 400          -- the blast area of a missile that is a nuke
local SQUAT = .58         -- how low a cloud may be made for its cap to stay in the view, as a part of its height
local BANDS = 40          -- steps of the order from far to near

local clouds = {}
local known = {}          -- [blast] = its birth, once looked at
local missiles = {}       -- [when it was made] = {x, z, seen}: nuclear missiles in sight, where and when last seen
local nuclear = {}        -- [weapon] = whether its blast is that of a nuke

local function rnd(from, to) return from + (to - from) * math.random() end

local function scale(c) return c.power * c.fit * Slop(1.12, 1.55) end

local function begin(b, tick)
  local ground = N.ground(b.x // 1, b.z // 1) or b.h
  local wet = b.splash or ground < N.sea
  if b.h - math.max(ground, N.sea) > 90 then return end     -- a missile that was shot down
  local h = wet and N.sea or ground
  for i = 1, #clouds do
    local c = clouds[i]
    if tick - c.born < SOON and math.abs(c.x - b.x) + math.abs(c.z - b.z) < NEAR then return end
  end
  if #clouds == MOST then table.remove(clouds, 1) end
  clouds[#clouds + 1] = {x = b.x, z = b.z, h = h, born = tick, power = LEAST, goal = LEAST, wet = wet, seed = math.random(1, 4000), lean = rnd(-.35, .35),
    wind = N.windX or .16, ground = {}, low = 1, fit = 1}
  -- when its cap would leave the view, it is smaller and its stem shorter; that stays as it is, wherever the view goes
  local c = clouds[#clouds]
  local ui = UI.state()
  local x, y = c.x - ui.scrollX, c.z - h / 2 - ui.scrollZ
  if x > 0 and x < ui.viewW and y > 0 and y < ui.viewH then
    c.fit = math.max(.8, math.min(1, y / ((HEIGHT * .56 + CAP) * scale(c))) ^ .5)
    local s = scale(c)
    c.low = math.max(SQUAT, math.min(1, (y - CAP * s) * 2 / (HEIGHT * s * 1.12)))
  end
end

-- Follows the nuclear missiles in sight. One hits when it is gone: what bursts there now is known at once to be a nuke.
local function follow(tick)
  local shots, n = N.shots()
  for i = 1, n do
    local s = shots[i]
    local weapon = s.weapon
    local big = nuclear[weapon]
    if big == nil then
      local d = WeaponDefs[weapon]
      big = d and not d.interceptor and (d.area or 0) >= AREA or false
      nuclear[weapon] = big
    end
    if big then
      local m = missiles[s.tick] or {}
      missiles[s.tick] = m
      m.x, m.z, m.seen = s.x, s.z, tick
    end
  end
  for k, m in pairs(missiles) do if tick - m.seen > 6 or m.seen > tick then missiles[k] = nil end end
end
local function hit(b, tick)
  for k, m in pairs(missiles) do
    if m.seen < tick and math.abs(b.x - m.x) + math.abs(b.z - m.z) < 90 then
      missiles[k] = nil
      return true
    end
  end
  return false
end

-- Whether an explosion has a cloud, whose rings and gusts are then its own.
function N.nuked(b) return known[b] == b.born and b.size >= GIANT end

-- How far up a cloud is, from 0 to 1: it shoots up, slows down, and never quite stops.
local function risen(age) return 1 - math.exp(-age / RISE) + age * .0004 end
local function lasts() return math.floor(Slop(370, 470)) end

-- What falls out of it: embers at first, then ash.
local function shed(c, tick)
  local age, s = tick - c.born, scale(c)
  if age <= 2 and not c.wet then
    for i = 1, math.floor(Slop(18, 42)) do
      local turn, way = rnd(0, 2 * math.pi), rnd(1, 6) * s
      N.shard(c.x, c.z, c.h + 10, math.cos(turn) * way, math.sin(turn) * way, rnd(4, 13), rnd(1.5, 5), math.random(90, 260), .5, .3, .18, 1, i % 9 == 0)
    end
  end
  local top = c.h + HEIGHT * c.low * s * risen(age)
  if age > 25 and age < 170 and not c.wet then
    for _ = 1, math.floor(Slop(1.5, 5)) do
      local turn, way = rnd(0, 2 * math.pi), rnd(50, 150) * s
      N.shard(c.x + math.cos(turn) * way, c.z + math.sin(turn) * way * DEPTH, top - rnd(0, 120), math.cos(turn) * 1.4, math.sin(turn), rnd(-1, 2), rnd(1, 2.6),
        math.random(60, 110), 1, .55, .2, 1)
    end
  end
  if age > 90 and age < lasts() then
    for _ = 1, math.floor(Slop(1.2, 3.2)) do
      local grey = rnd(.5, .8)
      N.flake(c.x + rnd(-260, 260) * s, c.z + rnd(-170, 170) * s, c.h + rnd(180, 420) * s, rnd(-.3, .5), rnd(-.15, .15), rnd(.9, 1.8),
        rnd(1.4, 2.8), math.random(260, 420), grey, grey * .97, grey * .94, 0)
    end
  end
end

N.on("frame", "nuke", function()
  local tick = N.tick
  local blasts, dead = N.blasts(), N.deaths()
  -- a commander's end is known before its picture has grown
  for i = 1, #dead do
    local d = dead[i]
    if UnitDefs[d.type].categories.COMMANDER then begin({x = d.x, z = d.z, h = d.y, splash = false}, tick) end
  end
  follow(tick)
  local coming = next(missiles) ~= nil
  for i = 1, #blasts do
    local b = blasts[i]
    if coming and tick - b.born < 5 and not b.own and not b.late and hit(b, tick) then begin(b, tick) end
    if b.size >= GIANT and known[b] ~= b.born and not b.own then
      known[b] = b.born
      if not b.late and tick - b.born < 40 then begin(b, tick) end
    end
    -- the picture grows for a while, and its size tells a nuke from a commander
    if b.size >= GIANT and tick - b.born < 40 and not b.own then
      for k = 1, #clouds do
        local c = clouds[k]
        if math.abs(b.x - c.x) + math.abs(b.z - c.z) < NEAR / 4 then c.goal = math.max(c.goal, math.min(1.4, .4 + b.size / 550)) end
      end
    end
  end
  for i = #clouds, 1, -1 do
    local c = clouds[i]
    local age = tick - c.born
    -- its flash, or, when there was another just before, as soon as one may follow
    if age < WAIT and not c.flash and N.mayFlash() then c.flash = tick end
    if age < 25 then c.power = c.power + (c.goal - c.power) * .12 end
    if age >= SWELL and not c.burnt then
      c.burnt = true
      if N.scorch and not c.wet then
        local wide = math.min(250, 170 * c.goal * Slop(1, 1.45))
        N.scorch(c.x, c.z, wide)
        for i = 1, math.floor(Slop(0, 4)) do N.scorch(c.x + math.cos(i * 1.7 + c.seed) * wide * .75, c.z + math.sin(i * 1.7 + c.seed) * wide * .75, wide * .55) end
      end
    end
    if age >= lasts() or age < 0 then table.remove(clouds, i) else shed(c, tick) end
  end
end)

-- The colours of what cools down: from smoke through a dull red and orange to white.
local HOT = {{.74, .63, .53}, {.72, .27, .11}, {1.5, .52, .1}, {2.7, 1.35, .34}, {3.6, 2.9, 1.8}}
local STEPS = 32
local HotR, HotG, HotB = {}, {}, {}
for i = 0, STEPS do
  local at = i / STEPS * (#HOT - 1)
  local k = math.min(#HOT - 1, at // 1 + 1) | 0
  local part, a, b = at - k + 1, HOT[k], HOT[k + 1]
  HotR[i], HotG[i], HotB[i] = a[1] + (b[1] - a[1]) * part, a[2] + (b[2] - a[2]) * part, a[3] + (b[3] - a[3]) * part
end

-- The puffs of one cloud in any order, then all in the order in which they hide each other.
local count = 0
local UX, UZ, UH, UR, UA, Ur, Ug, Ub, US, Band = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local made, list, allowed = 0, {}, MAX_PUFFS
local X, Y, H, Radius, Alpha, Red, Green, Blue, Seed = {}, {}, {}, {}, {}, {}, {}, {}, {}
local starts, shown = {}, 1

-- `heat` from 0 to 1, `light` how bright its smoke is, `near` its place in the order from 0 to 1.
local function puff(x, z, h, radius, alpha, heat, light, near, seed, r, g, b)
  if alpha < .015 or made + count >= MAX_PUFFS then return end
  local n = count + 1
  count = n
  if heat > .02 then
    local k = heat >= 1 and STEPS or heat * STEPS // 1 | 0
    -- what glows is not shaded, what doesn't is
    local shade = heat + (1 - heat) * light
    local hr, hg, hb = HotR[k] * shade, HotG[k] * shade, HotB[k] * shade
    if r and heat < .3 then           -- dust that is still a little hot
      local part = heat / .3
      hr, hg, hb = r * light + (hr - r * light) * part, g * light + (hg - g * light) * part, b * light + (hb - b * light) * part
    end
    r, g, b = hr, hg, hb
  else
    r, g, b = (r or HOT[1][1]) * light, (g or HOT[1][2]) * light, (b or HOT[1][3]) * light
  end
  UX[n], UZ[n], UH[n], UR[n], UA[n], Ur[n], Ug[n], Ub[n], US[n] = x, z, h, radius, alpha < 1 and alpha or 1, r, g, b, seed
  local band = near * BANDS // 1 | 0
  Band[n] = band < 0 and 0 or band >= BANDS and BANDS - 1 or band
end

-- What makes each puff another, and the places of a sunflower's seeds, which fill a round evenly.
local Chance, Cos, Sin = {}, {}, {}
for i = 0, 1023 do Chance[i] = math.random() end
for i = 1, 300 do Cos[i], Sin[i] = math.cos(i * 2.39996), math.sin(i * 2.39996) end

local function cloud(c, tick, detail)
  local age, s, seed, life = tick - c.born, scale(c), c.seed, lasts()
  local sin, cos, exp, sqrt = math.sin, math.cos, math.exp, math.sqrt
  local Chance, Cos, Sin, at = Chance, Cos, Sin, seed
  local up = risen(age)
  local fade = age < life * .5 and 1 or (1 - (age - life * .5) / (life * .5)) ^ 1.3
  local swell = 1 + age * .0011                        -- it widens as it thins
  local tall = HEIGHT * c.low * s * up                            -- the middle of its cap over the ground
  local wide = 92 * s * (.3 + .7 * up) * swell         -- from the middle to the ring that rolls
  local thick = 56 * s * (.4 + .6 * up) * swell        -- the ring's own radius
  local drift = c.wind * age * age / (age + 120)         -- the wind takes hold of it slowly; its foot stays
  local heat = exp(-age / Slop(62, 85))
  local white = c.wet and 1.75 or 1                    -- over water it is steam

  -- the wall of dust, a circle on the ground
  if age < DUST_LIFE then
    local t = age / DUST_LIFE
    local walls = (84 * detail) // 1
    local far = (36 + 520 * s * (1 - exp(-age * .034))) * .8
    local thin = .8 * (1 - t) ^ 1.1
    local r, g, b = .92, .77, .58
    if c.wet then r, g, b = .85, .93, 1 end
    for i = 1, walls do
      local turn = 6.2832 * (i + Chance[at + i & 1023] * .8) / walls
      local reach = far * (.9 + .2 * Chance[at + 61 + i & 1023])
      local x, z = c.x + cos(turn) * reach, c.z + sin(turn) * reach
      local h = c.ground[i]
      if not h or (age + i) % 4 == 0 then
        h = math.max(N.sea, N.ground(x // 1, z // 1) or c.h)
        c.ground[i] = h
      end
      local radius = (15 + 44 * t ^ .6) * s * (.7 + .6 * Chance[at + 122 + i & 1023])
      puff(x, z, h + radius * .55, radius, thin, .5 * exp(-age / 9), .8 + .35 * Chance[at + 183 + i & 1023], .1, seed + i, r, g, b)
    end
  end

  -- the foot, dust that is sucked in and up
  local feet = (20 * detail) // 1
  local footWide = 105 * s * (.4 + .6 * math.min(1, age / 60)) * swell
  for i = 1, feet do
    local turn = i * 2.39996
    local out = sqrt((i - .5) / feet) * footWide
    local size = (22 + 16 * Chance[at + 244 + i & 1023]) * s * swell
    puff(c.x + cos(turn + age * .004) * out, c.z + sin(turn + age * .004) * out * .55, c.h + size * .8 + (1 - out / footWide) * 34 * s, size, .8 * fade,
      heat * .5 * (1 - out / footWide), (.78 + .3 * Chance[at + 305 + i & 1023]) * white, .16 + .06 * sin(turn), seed + 100 + i, .74, .62, .48)
  end

  -- the stem, whose puffs go up and begin anew at the ground
  local stems = (46 * detail) // 1
  for i = 1, stems do
    local part = ((i + Chance[at + 1100 + i & 1023]) / stems + age * .0055) % 1
    local side = Chance[at + 366 + i & 1023] * 2 - 1
    local column = (15 + 34 * (1 - part) ^ 4 + 12 * part ^ 5) * s * swell
    local round = side * side
    local size = (17 + 9 * Chance[at + 427 + i & 1023] + 12 * (1 - part) ^ 3) * s * swell
    local ends = math.min(1, part * 9, (1 - part) * 7)
    -- wound a little about itself
    local x = c.x + (side * column + sin(part * 9 + age * .02 + seed) * 5 * s) + (drift + c.lean * 60 * s) * part * part
    puff(x, c.z + (1 - round) * 10 * s, c.h + 12 * s + part * tall, size, .92 * ends * fade, heat * (1.1 - .55 * round) * (.45 + .6 * part) * (.75 + .5 * Chance[at + 976 + i & 1023]),
      (.66 + .3 * (1 - round) + .2 * Chance[at + 488 + i & 1023]) * white, .3 + .14 * (1 - round) + .1 * part, seed + 200 + i)
  end

  -- a collar of cloud that the shock draws out of the air
  if age > 14 and age < 100 then
    for k = 1, N.level >= 45 and 2 or 1 do
      local t = (age - 6 - 8 * k) / 78
      if t > 0 and t < 1 then
        local n = (40 * detail) // 1
        local across = (50 + 190 * t ^ .55) * s * (1.25 - .3 * k)
        local x0, h0 = c.x + c.lean * 60 * s * .3, c.h + tall * (k == 1 and .62 or .3)
        for i = 1, n do
          local turn = 6.2832 * i / n
          local front = sin(turn)
          puff(x0 + cos(turn) * across, c.z + front * across * .34, h0, (13 + 17 * t) * s, .3 * sin(3.1416 * t) ^ .7, 0, 1,
            front > 0 and .62 or .24, seed + 300 + i + 40 * k, .95, .97, 1)
        end
      end
    end
  end

  local cx, ch = c.x + drift + c.lean * 60 * s, c.h + 12 * s + tall
  -- the cap: a ring that rolls, up in its middle, out over the top and in again below
  local caps = (118 * detail) // 1
  local roll = 5.5 * (1 - exp(-age / 95)) + age * .006
  for i = 1, caps do
    local a = Chance[at + 549 + i & 1023] * 6.2832 - roll
    local out, over = cos(a), sin(a)
    local reach = wide + thick * out * .95
    local side, front = Cos[i], Sin[i]
    local size = thick * (.44 + .3 * Chance[at + 610 + i & 1023])
    -- the inside and the underside are the last to cool
    local inner = .5 - .3 * over - .28 * out
    puff(cx + side * reach, c.z + front * reach * DEPTH, ch + thick * over * 1.25, size, .95 * fade, heat * (.3 + 1.15 * inner) * (.65 + .7 * Chance[at + 915 + i & 1023]),
      (.84 + .36 * over + .22 * (Chance[at + 671 + i & 1023] - .5)) * white, .7 + .13 * front + .12 * over, seed + 400 + i)
  end
  -- and the dome over it
  local domes = (52 * detail) // 1
  for i = 1, domes do
    local out = sqrt((i - .5) / domes)
    local bulge = sqrt(1 - out * out * .92)
    local size = thick * (.5 + .28 * Chance[at + 732 + i & 1023])
    puff(cx + Cos[i + 200] * out * wide * 1.08, c.z + Sin[i + 200] * out * wide * DEPTH, ch + thick * (.55 + 1.75 * bulge), size, .95 * fade,
      heat * (.22 + .85 * Chance[at + 793 + i & 1023] ^ 1.5), (1 + .26 * (Chance[at + 854 + i & 1023] - .4)) * white, .84 + .09 * Sin[i + 200] - .05 * bulge, seed + 600 + i)
  end
end

N.on("build2", "nuke", function()
  if #clouds == 0 then
    made = 0
    return
  end
  N.keep("puffs", made)          -- in every frame anew
  if not N.stale(list, 1, 0) then return end
  local seen = 0
  for i = 1, #clouds do
    local c = clouds[i]
    local x, y = N.screen(c.x, c.z, c.h)
    c.seen = N.visible(x, y - 200 * scale(c), 620 * scale(c))
    if c.seen then seen = seen + 1 end
  end
  local crowd = #N.blasts() > CROWD and .6 or 1            -- a huge battle leaves less time for it
  local detail = math.min(crowd, 1.12 * crowd / math.max(1, seen)) * allowed / MAX_PUFFS
  -- slowly, as each puff moves when their number changes
  shown = made > 0 and shown + math.max(-.02, math.min(.02, detail - shown)) or detail
  made = 0
  for i = 1, #clouds do
    if clouds[i].seen then
      count = 0
      cloud(clouds[i], N.tick, shown)
      for k = 0, BANDS do starts[k] = 0 end
      for k = 1, count do starts[Band[k] + 1] = starts[Band[k] + 1] + 1 end
      for k = 1, BANDS do starts[k] = starts[k] + starts[k - 1] end
      for k = 1, count do
        local at = starts[Band[k]] + 1
        starts[Band[k]] = at
        at = at + made
        X[at], Y[at] = N.screen(UX[k], UZ[k], UH[k])
        H[at], Radius[at], Alpha[at], Red[at], Green[at], Blue[at], Seed[at] = UH[k], UR[k], UA[k], Ur[k], Ug[k], Ub[k], US[k]
      end
      made = made + count
    end
  end
  N.size(list, made)
  N.keep("puffs", made)
end)

-- One flash: it swells, and then dies away without a flicker.
local function flash(age)
  if age < SWELL then return math.sin(math.pi / 2 * (age + 1) / (SWELL + 1)) end
  return math.exp(-(age - SWELL) / 13)
end

local function dazzle(c, x, y, age)
  local f = flash(age)
  -- less of one the farther out of the view it is
  local dx, dy = math.max(0, math.abs(x - N.left - N.width / 2) - N.width / 2), math.max(0, math.abs(y - N.top - N.height / 2) - N.height / 2)
  local white = f * math.max(0, 1 - (dx + dy) / 900) * Slop(.75, .97)
  if white > .004 then
    N.flash(1, .97, .88, white)
  end
  -- the light is there at once, in the tick that the flash was granted for, and only fades
  f = math.exp(-age / 14)
  N.light(x, y, Slop(1100, 2000), 3 * f, 2.7 * f, 2 * f, c.h + 120)
end

-- Rings, one after another, and gusts with the first of them.
local function shocks(c, x, y, age, s)
  for k = 1, math.floor(Slop(2, 5)) do
    local t = (age - (k - 1) * 13) / (34 + 4 * k)
    if t >= 0 and t < 1 then
      local radius = 20 + 900 * s * (1 - (1 - t) ^ 2) * (1 - .1 * k)
      local strong = Slop(26, 58) * (1 - t) ^ 1.4 * .72 ^ (k - 1)
      if N.visible(x, y, radius + 80) and strong > .3 then
        N.ring(x, y, radius, 40 + 70 * t, strong)
        if Paint.gust and k <= 3 and N.room("gusts", 1) == 1 then Paint.gust(x, y, radius, 170, Slop(.8, 1.6) * (1 - t) ^ .7) end
      end
    end
  end
end

N.on("draw2", "nuke", function()
  local tick = N.tick
  if made > 0 then
    N.shift(list, made, X, Y)
    local n = N.room("puffs", made, true)
    if n > 0 then Paint.puffs(X, Y, H, Radius, Alpha, Red, Green, Blue, Seed, n) end
    -- with less room than that, the next cloud is made of fewer: the ones left out here are its top
    allowed = n < made and math.max(60, n) or math.min(MAX_PUFFS, allowed + 5)
  end
  for i = 1, #clouds do
    local c = clouds[i]
    local age, s = tick - c.born, scale(c)
    local x, y = N.screen(c.x, c.z, c.h)
    local tall = HEIGHT * c.low * s * risen(age)
    if c.flash and tick - c.flash < 80 then dazzle(c, x, y, tick - c.flash) end
    -- the fire within lights the cloud, and the ground below it
    local fire = math.exp(-age / 60)
    if fire > .03 then
      local flicker = .92 + .16 * N.sway(tick, c.seed)
      N.light(x, y - tall / 2, 330 * s, 1.9 * fire * flicker, .8 * fire * flicker, .22 * fire * flicker, c.h + tall * .85)
      N.light(x, y, 420 * s, 1.5 * fire, .62 * fire, .16 * fire, c.h + 60)
      N.flare(x, y - tall / 2, Slop(420, 900) * (.5 + .5 * fire), 3.2 * fire ^ 3.2, 1, .85, .6)
    end
    shocks(c, x, y, age, s)
  end
end)
