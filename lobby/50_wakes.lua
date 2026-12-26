-- Wakes: the water parts at a boat's bow into two soft arms that spread into a V, and behind its stern there is a strip of churned
-- foam that breaks up into patches. A hovercraft over water leaves a faint strip of spray alone, and a submarine down deep nothing.
--
-- btm draws a line of pieces with a height as a V, its arms near the edges, and one without as churned water.
--
-- A track is the boat's path in map positions, sampled by distance. What is drawn depends only on the samples and their age,
-- so a trail stays where it was made while the view scrolls and after the boat turns, stops or goes out of sight.
local LIFE = 130         -- ticks a piece of the trail lasts; these four grow with the slop, in `scale` below
local MAX_SPREAD = .4     -- pixels a tick that the arms run sideways at most
local WIDE, FOAMY = 1, 1  -- times the widths, and times the height and foam, which stay solid for longer
local SPACING = 24        -- pixels between samples, at least
local SAMPLES = 32        -- of one track; a power of two, as Lua makes the room for them
local MAX_TRACKS = 200
local MANY = 1000         -- pieces from which every trail is drawn more coarsely
local MAX_WAKES = 1600    -- pieces in a frame, of the 4096 there may be
local FULL_SPEED = 2      -- pixels a tick from which a wake is at its strongest
local MIN_SPEED = .15
local ARM_HEIGHT, ARM_FOAM, MID_FOAM = .6, .45, .5
local SPRAY = .45         -- a hovercraft's foam beside a boat's
local ABOVE, BELOW = 4, -10    -- the hull's top over the sea: a full wake, and none (a submarine)
local LOST = 10           -- a boat unseen for more ticks than this begins a new piece of trail

local tracks, byId, spare = {}, {}, {}
-- The frame's pieces, as Paint.wakes takes them: the ends a and b, and at each half the width, the height and the foam.
local pieces, list = 0, {}
local AX, AY, BX, BY, WA, WB, HA, HB, FA, FB = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local function piece(ax, ay, bx, by, wa, wb, ha, hb, fa, fb)
  local n = pieces + 1
  pieces = n
  AX[n], AY[n], BX[n], BY[n], WA[n], WB[n], HA[n], HB[n], FA[n], FB[n] = ax, ay, bx, by, wa, wb, ha, hb, fa, fb
end

-- A track holds its samples in columns, as a ring of SAMPLES places. The head is where the boat was seen last.
local COLUMNS = {"x", "z", "nx", "nz", "born", "power", "spread", "rough", "gap", "number"}

local function newTrack(boat, tick)
  local t = table.remove(spare)
  if not t then
    t = {}
    for _, c in ipairs(COLUMNS) do t[c] = {} end
  end
  t.id, t.first, t.count, t.made = boat.id, 0, 0, 0
  t.hx, t.hz, t.hnx, t.hnz, t.seen = boat.x, boat.z, 0, 0, tick
  t.hpower, t.hspread, t.hrough, t.still = 0, 0, 1, false
  return t
end

-- Makes the head a sample. `gap`: nothing joins it to the one before.
local function sample(t, gap)
  if t.count == SAMPLES then
    t.first, t.count = (t.first + 1) % SAMPLES, t.count - 1
  end
  local i = (t.first + t.count) % SAMPLES + 1
  t.count, t.made = t.count + 1, t.made + 1
  t.x[i], t.z[i], t.nx[i], t.nz[i] = t.hx, t.hz, t.hnx, t.hnz
  t.born[i], t.power[i], t.spread[i] = t.seen, t.hpower, t.hspread
  t.rough[i], t.gap[i], t.number[i] = t.hrough, gap, t.made
  t.hrough = .94 + .12 * math.random()        -- uneven foam
end

local function follow(t, boat, tick, sea)
  local jump = 64 + 4 * boat.speed * (tick - t.seen)
  local away = tick - t.seen > LOST or math.abs(boat.x - t.hx) + math.abs(boat.z - t.hz) > jump
  if away then sample(t, false) end
  -- A boat that stops ends its trail there, and one that sets off again begins a new piece: else the old waves, which ran on
  -- sideways meanwhile, would be joined to its bow.
  local still = boat.speed < MIN_SPEED
  if t.still and not still then away = true end
  t.hx, t.hz, t.seen = boat.x, boat.z, tick
  t.length, t.width, t.hover = boat.length, boat.width, boat.hover

  local power = still and 0 or math.min(1, boat.speed / FULL_SPEED) ^ .5
  power = power * math.min(1.25, .55 + boat.width / 80)     -- a big ship moves more water
  power = power * (boat.hover or math.max(0, math.min(1, (boat.top - sea - BELOW) / (ABOVE - BELOW))))
  t.hpower = away and power or t.hpower + (power - t.hpower) * .2
  -- the faster the boat the narrower the V, as waves run sideways no faster than MAX_SPREAD
  t.hspread = MAX_SPREAD * math.min(1, .35 + .65 * boat.speed / FULL_SPEED)

  local stopped = still and not t.still
  t.still = still
  if not still then t.hnx, t.hnz = -boat.vz / boat.speed, boat.vx / boat.speed end   -- across the way it goes, not its heading
  if t.count == 0 or away then return sample(t, true) end
  local i = (t.first + t.count - 1) % SAMPLES + 1
  local dx, dz = t.hx - t.x[i], t.hz - t.z[i]
  local d = math.sqrt(dx * dx + dz * dz)
  -- a fast boat's samples are further apart, so that its whole trail fits in SAMPLES
  if stopped or d >= math.max(SPACING, boat.speed * LIFE / (SAMPLES - 4)) then sample(t, false) end
end

-- The hovercraft in sight, as Slopify.boats has the boats; `hover` is SPRAY over water and 0 on land.
local hovers, hoverTypes = {}, {}
local function hovercraft(tick, all, count)
  local v = Slopify.units()
  for i = 1, v.n do
    local type = v.type[i]
    local d = hoverTypes[type]
    if d == nil then
      local u = UnitDefs[type]
      d = u and u.canHover and u.mobile and not u.flying and {math.max(16, u.modelLength), math.max(8, u.modelWidth)} or false
      hoverTypes[type] = d
    end
    if d and not v.building[i] then
      local id, x, z = v.id[i], v.x[i], v.z[i]
      local m = hovers[id]
      if not m or tick < m.seen or tick - m.seen > LOST then
        m = {id = id, x = x, z = z, vx = 0, vz = 0, seen = tick - 1}
        hovers[id] = m
      end
      local passed = math.max(1, tick - m.seen)
      local keep = .85 ^ passed
      m.vx, m.vz = (x - m.x) / passed * (1 - keep) + m.vx * keep, (z - m.z) / passed * (1 - keep) + m.vz * keep
      m.speed = math.sqrt(m.vx * m.vx + m.vz * m.vz)
      m.x, m.z, m.top, m.seen, m.length, m.width = x, z, v.y[i], tick, d[1], d[2]
      m.hover = Map.height(x, z) < Slopify.sea and SPRAY or 0
      count = count + 1
      all[count] = m
    end
  end
  for id, m in pairs(hovers) do
    if m.seen ~= tick then hovers[id] = nil end
  end
  return count
end

local all = {}
local function update(tick)
  local sea = Slopify.sea
  local boats, count = Slopify.boats(tick)
  for i = 1, count do all[i] = boats[i] end
  count = hovercraft(tick, all, count)
  for i = 1, count do
    local b = all[i]
    local t = byId[b.id]
    if not t and b.speed >= MIN_SPEED and b.hover ~= 0 and #tracks < MAX_TRACKS then
      t = newTrack(b, tick)
      byId[b.id] = t
      tracks[#tracks + 1] = t
    end
    if t then follow(t, b, tick, sea) end
  end
  for i = #tracks, 1, -1 do
    local t = tracks[i]
    -- the oldest sample goes when the one after it is past its life too: it is the far end of a piece until then
    while t.count > 1 and tick - t.born[(t.first + 1) % SAMPLES + 1] >= LIFE do
      t.first, t.count = (t.first + 1) % SAMPLES, t.count - 1
    end
    local idle = t.count == 1 and t.hpower < .01 and tick - t.born[t.first + 1] >= LIFE
    if idle or tick - t.seen >= LIFE or t.seen > tick then
      byId[t.id] = nil
      tracks[i] = tracks[#tracks]
      tracks[#tracks] = nil
      spare[#spare + 1] = t
    end
  end
end

-- What each age does to a wake: worked out once for a level. Of what there was at the boat, Arm is left of the arms' height, Thin of
-- their foam and Foam of the churned water's; Way is how far the arms have run, for a spread of 1: less and
-- less in a tick. Spreads is how far the churned water has, of 1 in the end.
local Arm, Thin, Foam, Way, Spreads, agesOf = {}, {}, {}, {}, {}, nil
local function ages()
  if agesOf == LIFE then return end
  agesOf = LIFE
  for age = 0, LIFE do
    local k = age / LIFE
    Spreads[age] = k ^ .7
    Arm[age], Thin[age], Foam[age], Way[age] = (1 - k) ^ 1.2, (1 - k) ^ 2.6, (1 - k) ^ 1.6, age * (1 - .38 * k)
  end
end

-- A track's sections from the oldest to the boat, as columns: where, half the width of the V, its height and foam, and half the width
-- and the foam of the churned water. `Cut`: nothing joins it to the one before.
local SX, SY, SW, SH, SF, SV, SC, Cut = {}, {}, {}, {}, {}, {}, {}, {}
local function draw(t, tick, sea, stride)
  local left, top, right, bottom, ox, oy = Slopify.edges()
  local reach = t.length + t.width + MAX_SPREAD * LIFE + 40
  left, top, right, bottom, oy = left - reach, top - reach, right + reach, bottom + reach, oy - sea / 2
  local X, Z, Born, Power, Spread, Rough, Gap, Number = t.x, t.z, t.born, t.power, t.spread, t.rough, t.gap, t.number
  local first, count, width = t.first, t.count, t.width
  local min, abs = math.min, math.abs
  local n, cut = 0, true
  for k = 0, count do
    local i = (first + k) % SAMPLES + 1
    local head = k == count
    local gap = not head and Gap[i]
    -- with too many boats only every second (fourth, ...) sample counts, always the same ones; ends of a line always do
    if head or gap or k == 0 or Number[i] % stride == 0 or k + 1 < count and Gap[(first + k + 1) % SAMPLES + 1] then
      local x, y, age, power, spread, rough
      if head then
        x, y, age, power, spread, rough = ox + t.hx, oy + t.hz, tick - t.seen, t.hpower, t.hspread, t.hrough
      else
        x, y, age, power, spread, rough = ox + X[i], oy + Z[i], tick - Born[i], Power[i], Spread[i], Rough[i]
      end
      if gap then cut = true end
      if x > left and x < right and y > top and y < bottom then
        -- the head is often almost at the last sample
        if not cut and abs(x - SX[n]) + abs(y - SY[n]) <= 1 then n = n - 1 cut = Cut[n + 1] end
        if age > LIFE then age = LIFE end
        n = n + 1
        SX[n], SY[n], Cut[n] = x, y, cut
        local strong = power * FOAMY
        SW[n] = (width * .62 + 3) * (.6 + .4 * WIDE) + spread * Way[age]
        SH[n], SF[n] = min(1, ARM_HEIGHT * strong * Arm[age]), min(1, ARM_FOAM * strong * Thin[age] * rough)
        SV[n], SC[n] = (width * (.3 + .62 * Spreads[age]) + 2) * WIDE, min(.85, MID_FOAM * strong * Foam[age] * rough)
        cut = false
      else
        cut = true
      end
    end
  end
  if n < 1 then return end
  if pieces + 2 * n + 1 > MAX_WAKES then return end
  if not t.hover then
    for k = 2, n do
      local a = k - 1
      if not Cut[k] and SH[a] + SH[k] > .004 then piece(SX[a], SY[a], SX[k], SY[k], SW[a], SW[k], SH[a] + .001, SH[k] + .001, SF[a], SF[k]) end
    end
    -- The bow, that way ahead of the boat's middle, parts the water: the direction of travel is the normal turned back by a quarter.
    local bow = t.length * .5
    if not Cut[n] and SH[n] > .01 and tick - t.seen <= 1 then
      piece(SX[n], SY[n], SX[n] + t.hnz * bow, SY[n] - t.hnx * bow, SW[n], width * .12 + 1, SH[n] + .001, SH[n] + .001, SF[n], min(1, SF[n] * 1.7))
    end
  end
  for k = 2, n do
    local a = k - 1
    if not Cut[k] and SC[a] + SC[k] > .01 then piece(SX[a], SY[a], SX[k], SY[k], SV[a], SV[k], 0, 0, SC[a], SC[k]) end
  end
end

-- As Slop up to level 50; from there on it rises less, to `top` at 100, where full wakes would hide the sea.
local function upTo(at0, at100, top)
  local over = Slopify.level - 50
  if over <= 0 then return Slop(at0, at100) end
  local half = (at0 + at100) / 2
  return half + (top - half) * over / 50
end

local function scale()
  LIFE, MAX_SPREAD = math.floor(upTo(130, 240, 215)), upTo(.4, .8, .7)
  WIDE, FOAMY = upTo(.9, 1.35, 1.25), upTo(1, 1.9, 1.7)
end

local function build()
  if not Slopify.stale(list, 1, 0) then return end
  scale()
  ages()
  local sea, wanted = Slopify.sea, 0
  for i = 1, #tracks do
    local t = tracks[i]
    local x, y = Slopify.screen(t.hx, t.hz, sea)
    -- a track as a whole is near its boat: at most LIFE ticks of travel away
    t.near = Slopify.visible(x, y, 8 * LIFE)
    if t.near then wanted = wanted + 2 * t.count end
  end
  local stride = 1
  while wanted / stride > MANY do stride = stride * 2 end
  pieces = 0
  for i = 1, #tracks do
    if tracks[i].near then draw(tracks[i], Slopify.tick, sea, stride) end
  end
  Slopify.size(list, pieces)
end

if Slopify.water and Slopify.sea > 0 then
  Slopify.on("frame", "wakes", function()
    scale()
    update(Slopify.tick)
  end)
  Slopify.on("build", "wakes", build)
  Slopify.on("draw", "wakes", function()
    if pieces == 0 then return end
    Slopify.shift(list, pieces, AX, AY, BX, BY)
    Paint.wakes(AX, AY, BX, BY, WA, WB, HA, HB, FA, FB, Slopify.room("wakes", pieces))
  end)
end
