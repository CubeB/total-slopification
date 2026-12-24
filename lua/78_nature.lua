-- Living ground: trees and grass sway in a wind that turns and changes, gusts pass over the map, and explosions and big guns push the
-- plants away from them. The more slop, the more leaves are torn off.
local N = Slopify
if not Paint.wind then return end

local TURN, CHANGE = 900, 210       -- ticks in which the wind may turn about, and get stronger or weaker
local FRONT = 13          -- pixels a tick that a passing gust goes
local AWAY = 1700         -- pixels upwind of the view's middle where one begins, as the ring it is a part of
local LEAST = 36          -- pixels: the size of an explosion that pushes plants, at least
local MAX_PUSHES = 28     -- of explosions and guns in a frame, the strongest
local MAX_GUNS = 24
local RISE = 300          -- ticks in which it rises after the start
local LOOK = 40           -- ticks between two looks for trees that lose leaves: each goes through all of the map's features
local KNOWN = 600         -- ticks for which it goes by the same look
local NEAREST = 40        -- trees that a blast tears leaves from

local seed = math.random(1, 100000)
local gust, nextGust      -- the one that passes: {x, z (its ring's middle), radius, strength, till}
local guns, nextGun = {}, 0
local torn, looked = {}, -1000      -- torn: [blast] = its birth, once its leaves have flown

-- Smooth noise from 0 to 1 over the ticks.
local function wave(channel, tick, period)
  local k, t = tick // period, tick % period / period
  local a, b = N.noise(k, seed + channel), N.noise(k + 1, seed + channel)
  return a + (b - a) * t * t * (3 - 2 * t)
end

local strength, heading = 0, 0
local calm = 0            -- the wind rises from it: from 0 to 1 after the commander's drop, which it leaves alone
local function blow(tick)
  calm = N.dropping and 0 or math.min(1, calm + N.steps / RISE)
  heading = 6.2832 * N.noise(seed, 1) + 2.4 * (wave(1, tick, TURN) - .5) + .5 * (wave(2, tick, CHANGE) - .5)
  strength = calm * Slop(.45, 1.5) * (.55 + .9 * wave(3, tick, CHANGE))
  N.windX, N.windZ = math.cos(heading) * strength * .3, math.sin(heading) * strength * .3      -- pixels a tick, for what drifts
end

-- Ones that a tree loses: tiny green shards that the push carries off.
local function leaves(x, z, h, push, many)
  for _ = 1, many do
    local green, turn = .55 + .5 * math.random(), 6.2832 * math.random()
    local way = push * (.4 + .9 * math.random())
    N.flake(x + 14 * math.random() - 7, z + 6 * math.random() - 3, h + 16 + 34 * math.random(), math.cos(heading) * strength * .5 + math.cos(turn) * way,
      math.sin(heading) * strength * .5 + math.sin(turn) * way, .35 + .5 * math.random(), 1.3 + 1.3 * math.random(), math.random(90, 190),
      .3 * green + (math.random() < .15 and .4 or 0), .62 * green, .14 * green, 0)
  end
end

local function tear(blasts, tick)
  if N.level < 35 or tick - looked < LOOK then return end
  for i = 1, #blasts do
    local b = blasts[i]
    if not b.own and b.size >= 70 and torn[b] ~= b.born and tick - b.born < 30 and not b.late then
      torn[b], looked = b.born, tick
      local reach = math.min(420, 60 + b.size * 1.1)
      local trees = N.trees(b.x, b.z, reach, KNOWN)
      local step = math.max(1, #trees / NEAREST)
      for k = 1, #trees, step do
        local t = trees[k // 1]
        leaves(t.x, t.z, t.h, 1.4 * (1 - t.far / reach), math.ceil(Slop(0, 4) * (1 - t.far / reach)))
      end
      return
    end
  end
end

N.on("frame", "nature", function()
  local tick = N.tick
  blow(tick)
  if N.dropping then return end
  if gust and tick > gust.till then gust = nil end
  if not nextGust then nextGust = tick + 60 end
  if not gust and tick >= nextGust and N.scrollX then
    local x, z = N.scrollX + N.width / 2, N.scrollY + N.height / 2
    local turn = heading + (math.random() - .5) * .5
    local across = AWAY + N.width / 2 + N.height / 2
    gust = {x = x - math.cos(turn) * AWAY, z = z - math.sin(turn) * AWAY, born = tick, from = math.max(200, AWAY - N.width / 2 - N.height / 2 - 200),
      strength = Slop(.7, 2) * (.7 + .6 * math.random()), wide = 180 + 200 * math.random(), till = tick + across // FRONT}
    nextGust = gust.till + math.random(math.floor(Slop(150, 25)), math.floor(Slop(420, 110)))
  end
  local fired, count = N.fired()
  for i = 1, count do
    local f = fired[i]
    local size = f.kind == 4 and N.calibre(f.shot.weapon) or 0
    if size > .35 then
      nextGun = nextGun % MAX_GUNS + 1
      local g = guns[nextGun] or {}
      guns[nextGun] = g
      g.x, g.z, g.h, g.born, g.size = f.x, f.z, f.h, tick, size
    end
  end
  tear(N.blasts(), tick)
end)

local pushes = 0
local PX, PY, PR, PW, PS, Value = {}, {}, {}, {}, {}, {}
local function push(x, y, radius, width, strong)
  if strong < .1 or not N.visible(x, y, radius + width) then return end
  local n = pushes + 1
  pushes = n
  PX[n], PY[n], PR[n], PW[n], PS[n], Value[n] = x, y, radius, width, math.min(4, strong), strong * 16
end

N.on("draw2", "nature", function()
  if N.dropping then return end
  local tick = N.tick
  Paint.wind(math.min(4, strength), heading)
  if not Paint.gust then return end
  pushes = 0
  local strong, far = Slop(.8, 2.4), Slop(1.6, 2.8)
  local blasts = N.blasts()
  for i = 1, #blasts do
    local b = blasts[i]
    local size, age = b.size, tick - b.born
    if age > 43 then size = 0 end
    -- a mushroom cloud has gusts of its own
    if size >= LEAST and b.off < size * far + 80 and not b.own and age >= 0 and not b.late and not (N.nuked and N.nuked(b)) then
      local life = math.min(44, 12 + size * .1)
      if age < life then
        local t = age / life
        push(b.sx, b.sy, 8 + math.min(900, size * far) * (1 - (1 - t) ^ 2), 40 + size * .35, strong * math.min(1.3, .3 + size / 200) * (1 - t))
      end
    end
  end
  for i = 1, #guns do
    local g = guns[i]
    local age = tick - g.born
    if age >= 0 and age < 14 then
      local x, y = N.screen(g.x, g.z, g.h)
      push(x, y, 10 + age * 9 * g.size, 40, strong * .6 * g.size * (1 - age / 14))
    end
  end
  local level, room = N.cut(Value, pushes, MAX_PUSHES)
  for i = 1, pushes do
    local l = math.min(63, Value[i] // 1)
    if l == level then room = room - 1 end
    if (l > level or l == level and room >= 0) and N.room("gusts", 1) == 1 then Paint.gust(PX[i], PY[i], PR[i], PW[i], PS[i]) end
  end
  if gust and N.room("gusts", 1) == 1 then
    local x, y = N.screen(gust.x, gust.z, 0)
    Paint.gust(x, y, math.min(4096, gust.from + (tick - gust.born) * FRONT), gust.wide, math.min(4, gust.strength))
  end
end)
