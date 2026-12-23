-- Wreckage: units and buildings fly to pieces when they die, and larger explosions on land throw up earth.
if not Fx.shards or not View.deaths then return end

local MOST_A_TICK = 260   -- pieces thrown in one tick; a battle's end shall not empty the ring at once
local EARTH = 60          -- pixels: the size of an explosion that throws up earth, at least

local left = 0            -- pieces this tick may still throw

local function rnd(from, to) return from + (to - from) * math.random() end

local function scrap(u)
  local d = UnitDefs[u.type]
  local wide = 8 * math.max(d.footprintX, d.footprintZ)
  local worth = math.sqrt(math.max(1, d.metal))
  local n = math.min(left, math.floor((12 + worth * 1.1 + wide * .5) * Slop(1.3, 4)))
  left = left - n
  local fast, large = Slop(.9, 1.5) * (1 + wide / 160), math.min(16, 4 + wide * .13)
  local team = Slopify.teamColour(u.owner)
  local middle = u.y + d.modelHeight * .4
  for i = 1, n do
    local turn, way = rnd(0, 2 * math.pi), rnd(.4, 2.6) * fast
    local vx, vz, vh = math.cos(turn) * way, math.sin(turn) * way, rnd(1.6, 5.2) * fast
    local x, z = u.x + rnd(-.4, .4) * wide, u.z + rnd(-.4, .4) * wide
    if i % 3 == 0 then
      -- a spark: small, white hot and soon gone
      Slopify.shard(x, z, middle, vx * 1.6, vz * 1.6, vh * 1.1, rnd(1, 2), math.random(18, 40), 1, .7, .35, 1)
    else
      local r, g, b
      if i % 5 == 1 then
        r, g, b = team[1], team[2], team[3]
      else
        r = rnd(.22, .62)
        g, b = r * .98, r * 1.02
      end
      local size = rnd(.45, 1) * large
      local hot = i % 4 == 0
      Slopify.shard(x, z, middle, vx, vz, vh, size, math.random(150, 420), r, g, b, hot and rnd(.6, 1) or 0, hot and size > 2.5)
    end
  end
end

local function earth(b)
  local n = math.min(left, math.floor((b.size - 30) * .2 * Slop(1, 4)))
  left = left - n
  local fast = Slop(.9, 1.4) * math.min(1.8, .8 + b.size / 300)
  for i = 1, n do
    local turn, way, dark = rnd(0, 2 * math.pi), rnd(.3, 2) * fast, rnd(.6, 1.1)
    Slopify.shard(b.x, b.z, b.h + 2, math.cos(turn) * way, math.sin(turn) * way, rnd(2, 5.5) * fast, rnd(1.8, 5), math.random(70, 200),
      .42 * dark, .32 * dark, .21 * dark, i % 6 == 0 and .7 or 0)
  end
end

Slopify.on("frame", "wreckage", function()
  left = MOST_A_TICK
  local dead = Slopify.deaths()
  for i = 1, #dead do scrap(dead[i]) end
  local blasts = Slopify.blasts()
  for i = 1, #blasts do
    local b = blasts[i]
    if not b.thrown and b.size >= EARTH and left > 0 then
      b.thrown = true
      local ground = Slopify.ground(b.x // 1, b.z // 1)
      -- not from one in the air or on water
      if not b.own and not b.splash and not b.late and ground and ground >= Slopify.sea and b.h - ground < 24 then earth(b) end
    end
  end
end)

Slopify.on("draw", "wreckage", function() end)      -- for the panel, which asks for a script's "draw"; 68_debris.lua draws the pieces
