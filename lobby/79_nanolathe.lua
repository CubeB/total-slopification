-- Nanolathe overdrive: what is being built is a glowing hologram in its owner's colour, a beam scans it up and down, sparks and lights
-- run along the nanolathe's spray, and what is finished says so with a flash and a ring.
local N = Slopify
if not Paint.build then return end

local MAX_WORKS = 128     -- unfinished units shown so; btm takes no more
local IDLE = 45           -- ticks without progress after which nobody works on it: it dims, and has no beam or sparks
local ASK = 10            -- ticks between two looks at who builds what
local MAX_ASKED = 24      -- own builders asked for their orders at a time
local DONE = 26           -- ticks that the flash of a finished one lasts
local MAX_DONE = 24
local MAX_TRAILS = 200
local MAX_SCANNED = 28
local SPARKS = 26         -- sparks a tick in all
local MAX_LIGHTS = 60

local works, count = {}, 0          -- [unit] = {x, z, h, wide, long, tall, r, g, b, built, busy (the tick of its last progress), seen, from}
local order = {}                    -- the ones in sight now, 1 to count
local done = {}
local builders = {}                 -- the own builders that may be at work: {x, z, h, target}

local function rnd(from, to) return from + (to - from) * math.random() end

-- The colour of a side as light: black and dark ones would not glow.
local glowing = {}
local function glow(owner)
  local c = glowing[owner]
  if not c then
    local t = N.teamColour(owner)
    local most = math.max(t[1], t[2], t[3], .01)
    local function part(v) return .16 + .84 * v / most end
    c = {part(t[1]), part(t[2]), part(t[3])}
    if most < .2 then c = {.55, .75, 1} end
    glowing[owner] = c
  end
  return c
end

local canBuild = {}
local function reach(type)
  local r = canBuild[type]
  if r == nil then
    local d = UnitDefs[type]
    r = d and d.builder and {range = math.max(60, d.buildRange) + 50, high = d.modelHeight * .7, still = not d.mobile} or false
    canBuild[type] = r
  end
  return r
end

-- Who of the player's own units works on what. Of others' it isn't known, and nothing is made up.
local ORDERS = {"target"}
local function near(x, z, far)
  for k = 1, count do
    local w = order[k]
    if math.abs(w.x - x) < far and math.abs(w.z - z) < far then return w end
  end
end
local function ask(v)
  local n, asked = 0, 0
  for i = 1, v.n do
    if v.own[i] and not v.building[i] and not v.moving[i] then
      local r = reach(v.type[i])
      if r and asked < MAX_ASKED then
        asked = asked + 1
        local x, z, target = v.x[i], v.z[i], nil
        -- one that stands on a factory's pad is built by it
        if r.still then target = near(x, z, 80) else
          local o = View.orders(v.id[i], ORDERS)
          if o.n > 0 then
            local w = works[o.target[1]]
            if w and (w.x - x) ^ 2 + (w.z - z) ^ 2 < (r.range + w.wide) ^ 2 then target = w end
          end
        end
        if target then
          n = n + 1
          local b = builders[n] or {}
          builders[n] = b
          b.id, b.x, b.z, b.h, b.target = v.id[i], x, z, v.y[i] + r.high, target.id
        end
      end
    end
  end
  for i = #builders, n + 1, -1 do builders[i] = nil end
end

N.on("frame", "nanolathe", function()
  local tick = N.tick
  local v = N.units()
  local ids, building, built = v.id, v.building, v.built
  count = 0
  for i = 1, v.n do
    local id = ids[i]
    if building[i] then
      if count < MAX_WORKS then
        local w = works[id]
        if not w or w.type ~= v.type[i] or w.owner ~= v.owner[i] then
          local d = UnitDefs[v.type[i]]
          local c = glow(v.owner[i])
          w = {id = id, type = v.type[i], owner = v.owner[i], wide = math.max(12, d.modelWidth), long = math.max(12, d.modelLength), tall = math.max(10, d.modelHeight),
            r = c[1], g = c[2], b = c[3], built = -1, busy = -1000, seed = math.random(1, 1000)}
          works[id] = w
        end
        w.x, w.z, w.h, w.seen = v.x[i], v.z[i], v.y[i], tick
        -- without the true progress its health tells; hidden, it is -1, and counts as at work
        local now = built and built[i] or v.health[i]
        if now > w.built or now < 0 then w.busy = tick end
        w.built = now
        count = count + 1
        order[count] = w
      end
    elseif works[id] then
      local w = works[id]
      works[id] = nil
      if tick - w.seen <= N.steps + 1 and w.type == v.type[i] then
        if #done == MAX_DONE then table.remove(done, 1) end
        w.x, w.z, w.h, w.born = v.x[i], v.z[i], v.y[i], tick
        done[#done + 1] = w
        for _ = 1, math.floor(Slop(14, 46)) do
          local turn, way = rnd(0, 6.2832), rnd(.6, 2.6)
          N.shard(w.x + rnd(-.4, .4) * w.wide, w.z + rnd(-.4, .4) * w.long, w.h + w.tall * rnd(.2, 1), math.cos(turn) * way, math.sin(turn) * way, rnd(1.5, 5),
            rnd(1, 2.4), math.random(20, 50), .4 + .6 * w.r, .4 + .6 * w.g, .4 + .6 * w.b, .5)
        end
      end
    end
  end
  for id, w in pairs(works) do
    if tick - w.seen > 5 then works[id] = nil end
  end
  for i = #done, 1, -1 do
    if tick - done[i].born >= DONE then table.remove(done, i) end
  end
  if tick % ASK == 0 or count == 0 then ask(v) end

  -- sparks where the work is, and some that fly along the spray
  local left = SPARKS
  local each = Slop(.5, 2.4)
  for i = 1, count do
    local w = order[i]
    if tick - w.busy < IDLE and left > 0 then
      local n = math.floor(each + math.random())
      left = left - n
      local edge = w.h + w.tall * (built and w.built / 1000 or .6)
      for _ = 1, n do
        N.shard(w.x + rnd(-.5, .5) * w.wide, w.z + rnd(-.5, .5) * w.long, edge, rnd(-1.4, 1.4), rnd(-1.1, 1.1), rnd(1, 3.4), rnd(.9, 1.9), math.random(12, 26),
          .5 + .5 * w.r, .5 + .5 * w.g, .5 + .5 * w.b, .3)
      end
    end
  end
end)

local trails, list = 0, {}
local AX, AY, BX, BY, WA, WB, HA, HB, OA, OB, TR, TG, TB = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local function trail(x1, z1, h1, x2, z2, h2, wa, wb, oa, ob, r, g, b)
  if trails == MAX_TRAILS then return end
  local n = trails + 1
  trails = n
  AX[n], AY[n] = N.screen(x1, z1, h1)
  BX[n], BY[n] = N.screen(x2, z2, h2)
  WA[n], WB[n], HA[n], HB[n], OA[n], OB[n], TR[n], TG[n], TB[n] = wa, wb, h1, h2, math.min(1, oa), math.min(1, ob), r, g, b
end

-- A beam across the thing, which goes up and down, and a fainter one that turns about it.
local function scan(w, tick, bright)
  local tall = w.tall * 1.15
  local t = (tick + w.seed) % 44 / 44
  local up = t < .5 and 2 * t or 2 - 2 * t
  up = up * up * (3 - 2 * up)
  local half, back = w.wide * .62, w.long * .5
  local h = w.h + 2 + tall * up
  local r, g, b = w.r * bright, w.g * bright, w.b * bright
  trail(w.x - half, w.z + back * .6, h, w.x, w.z + back * .6, h, .6, 1.7, 0, .95, r, g, b)
  trail(w.x, w.z + back * .6, h, w.x + half, w.z + back * .6, h, 1.7, .6, .95, 0, r, g, b)
  if N.level >= 30 then
    trail(w.x - half, w.z - back * .6, h, w.x + half, w.z - back * .6, h, .6, .6, .4, .4, r, g, b)
    local side = w.x + half * math.sin((tick + w.seed) * .09)
    trail(side, w.z + back, w.h, side, w.z + back, w.h + tall, .7, .7, .1, .6, r, g, b)
  end
end

local function spray(b, w, tick, bright)
  local x1, z1, h1 = b.x, b.z, b.h
  local tx, tz, th = w.x, w.z, w.h + w.tall * .5
  for k = 1, N.level >= 50 and 3 or 2 do
    -- each beam plays about over the thing
    local a = tick * (.11 + .03 * k) + b.id + k * 2.1
    local x2, z2, h2 = tx + math.sin(a) * w.wide * .4, tz + math.cos(a * 1.3) * w.long * .3, th + math.sin(a * .7) * w.tall * .4
    local x, z, h, thin = x1, z1, h1, .9
    -- in crooked pieces, more so the more slop
    local pieces, wild = 3, Slop(1.5, 9)
    for i = 1, pieces do
      local t = i / pieces
      local off = i < pieces and wild or 0
      local nx = x1 + (x2 - x1) * t + (N.noise(tick * 7 + i, b.id + k) - .5) * 2 * off
      local nz = z1 + (z2 - z1) * t + (N.noise(tick * 5 + i, b.id + k + 9) - .5) * 2 * off
      local nh = h1 + (h2 - h1) * t
      trail(x, z, h, nx, nz, nh, thin, thin, .7, .7, w.r * bright, w.g * bright, w.b * bright)
      x, z, h = nx, nz, nh
    end
  end
end

N.on("build2", "nanolathe", function()
  if not N.stale(list, 1, 1) then return end
  trails = 0
  if not Paint.trails then return end
  local tick, bright = N.tick, Slop(2.4, 6)
  for i = 1, #builders do
    local w = works[builders[i].target]
    if w and tick - w.busy < IDLE then spray(builders[i], w, tick, bright) end
  end
  for i = 1, math.min(count, MAX_SCANNED) do
    local w = order[i]
    local x, y = N.screen(w.x, w.z, w.h)
    if tick - w.busy < IDLE and N.visible(x, y, w.wide + w.tall) then scan(w, tick, bright) end
  end
end)

N.on("draw2", "nanolathe", function()
  local tick = N.tick
  local strong, light = Slop(1.1, 2.8), Slop(.28, .7)
  local lights = 0
  local n = N.room("builds", count)
  for i = 1, n do
    local w = order[i]
    local x, y = N.screen(w.x, w.z, w.h)
    local busy = tick - w.busy < IDLE
    local pulse = .85 + .15 * math.sin((tick + w.seed) * .21)
    Paint.build(w.id, busy and strong * pulse or strong * .45, w.r, w.g, w.b)
    if busy and lights < MAX_LIGHTS then
      lights = lights + 1
      N.light(x, y - w.tall / 4, 34 + (w.wide + w.tall) * .8, w.r * light * pulse, w.g * light * pulse, w.b * light * pulse, w.h + w.tall * .6)
    end
  end
  for i = 1, #builders do
    local b = builders[i]
    local w = works[b.target]
    if w and tick - w.busy < IDLE and lights < MAX_LIGHTS - 3 then
      for k = 1, 3 do
        local t = (tick * .05 + k / 3 + b.id * .37) % 1
        local h = b.h + (w.h + w.tall * .5 - b.h) * t
        local x, y = N.screen(b.x + (w.x - b.x) * t, b.z + (w.z - b.z) * t, h)
        N.light(x, y, Slop(24, 44), w.r * light * 1.3, w.g * light * 1.3, w.b * light * 1.3, h + 4)
        lights = lights + 1
      end
    end
  end
  for i = 1, #done do
    local w = done[i]
    local t = (tick - w.born) / DONE
    local x, y = N.screen(w.x, w.z, w.h)
    local size = math.min(110, (w.wide + w.long) / 2)
    local fade = (1 - t) ^ 2
    N.light(x, y - w.tall / 4, math.min(170, 50 + size * 1.1), (.6 + w.r) * light * 1.6 * fade, (.6 + w.g) * light * 1.6 * fade, (.6 + w.b) * light * 1.6 * fade, w.h + w.tall)
    N.flare(x, y - w.tall / 4, Slop(60, 130) * (.6 + size / 120), Slop(.7, 1.6) * fade, .4 + .6 * w.r, .4 + .6 * w.g, .4 + .6 * w.b)
    N.ring(x, y, 8 + size * Slop(1.4, 2.6) * (1 - (1 - t) ^ 2), 12 + size * .15, Slop(6, 18) * (1 - t) ^ 1.5)
  end
  if trails > 0 then
    N.shift(list, trails, AX, AY, BX, BY)
    local m = N.room("trails", trails)
    if m > 0 then Paint.trails(AX, AY, BX, BY, WA, WB, HA, HB, OA, OB, TR, TG, TB, m) end
  end
end)
