-- Wakes: each boat leaves two bow waves that spread into a V, and a strip of churned foam between them.
--
-- A track is the boat's path in map positions, sampled by distance. What is drawn depends only on the samples and their age,
-- so a trail stays where it was made while the view scrolls and after the boat turns, stops or goes out of sight.
local LIFE = 130         -- ticks a piece of the trail lasts; these four grow with the slop, in `scale` below
local MAX_SPREAD = .4     -- pixels a tick that the bow waves run sideways at most
local WIDE, FOAMY = 1, 1  -- times the widths, and times the height and foam, which stay solid for longer
local WIDEST = 23         -- half a piece's width at most: btm draws wider ones as a whole boat's V
local SPACING = 24        -- pixels between samples, at least
local SAMPLES = 32        -- of one track; a power of two, as Lua makes the room for them
local MAX_TRACKS = 200
local MANY = 1000         -- pieces from which every trail is drawn more coarsely
local MAX_WAKES = 1600    -- pieces in a frame, of the 4096 there may be
local FULL_SPEED = 2      -- pixels a tick from which a wake is at its strongest
local MIN_SPEED = .15
local ARM_HEIGHT, ARM_FOAM = .85, .7
local MID_HEIGHT, MID_FOAM = .35, .8
local ABOVE, BELOW = 4, -10    -- the hull's top over the sea: a full wake, and none (a submarine)
local LOST = 10           -- a boat unseen for more ticks than this begins a new piece of trail

local tracks, byId, spare = {}, {}, {}
-- The frame's pieces, as Fx.wakes takes them: the ends a and b, and at each half the width, the height and the foam.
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
  t.hrough = .85 + .3 * math.random()        -- uneven foam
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
  t.length, t.width = boat.length, boat.width

  local power = still and 0 or math.min(1, boat.speed / FULL_SPEED) ^ .7
  power = power * math.min(1, .45 + boat.width / 70)
  power = power * math.max(0, math.min(1, (boat.top - sea - BELOW) / (ABOVE - BELOW)))
  t.hpower = away and power or t.hpower + (power - t.hpower) * .2
  -- The waves of a slow boat run sideways almost as fast as a fast one's: else those from before and after a change of speed
  -- would drift apart, and the piece between them would lie across the trail.
  t.hspread = MAX_SPREAD * (.85 + .15 * math.min(1, boat.speed / FULL_SPEED))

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

local function update(tick)
  local sea = Slopify.sea
  local boats, count = Slopify.boats(tick)
  for i = 1, count do
    local b = boats[i]
    local t = byId[b.id]
    if not t and b.speed >= MIN_SPEED and #tracks < MAX_TRACKS then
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

-- What each age does to a wake: worked out once for a level. Fade[age] is what is left of it, and Arm and Foam that to the power .5 and 2.
local Fade, Arm, Foam, agesOf = {}, {}, {}, nil
local function ages()
  if agesOf == LIFE then return end
  agesOf = LIFE
  for age = 0, LIFE do
    local fade = 1 - age / LIFE
    Fade[age], Arm[age], Foam[age] = fade, fade ^ .5, fade ^ 2
  end
end

local function draw(t, tick, sea, stride)
  local left, top, right, bottom, ox, oy = Slopify.edges()
  local reach = t.length + t.width + MAX_SPREAD * LIFE + 40
  left, top, right, bottom, oy = left - reach, top - reach, right + reach, bottom + reach, oy - sea / 2
  local X, Z, NX, NZ, Born, Power, Spread, Rough, Gap, Number = t.x, t.z, t.nx, t.nz, t.born, t.power, t.spread, t.rough, t.gap, t.number
  local first, count, width, bow = t.first, t.count, t.width, t.length * .42
  local min, abs = math.min, math.abs
  local aSeen, ax, ay, afx, afy, aox, aoy, aw, ah, af, mw, mh, mf      -- the end before this one, ax nil for none
  for k = 0, count do
    local i = (first + k) % SAMPLES + 1
    local head = k == count
    local joined = head or not Gap[i]
    -- with too many boats only every second (fourth, ...) sample counts, always the same ones; ends of a line always do
    if head or not joined or k == 0 or Number[i] % stride == 0 or k + 1 < count and Gap[(first + k + 1) % SAMPLES + 1] then
      local bx, by, nx, nz, age, power, spread, rough
      if head then
        bx, by, nx, nz, age, power, spread, rough = ox + t.hx, oy + t.hz, t.hnx, t.hnz, tick - t.seen, t.hpower, t.hspread, t.hrough
      else
        bx, by, nx, nz, age, power, spread, rough = ox + X[i], oy + Z[i], NX[i], NZ[i], tick - Born[i], Power[i], Spread[i], Rough[i]
      end
      local seen = bx > left and bx < right and by > top and by < bottom
      if seen or aSeen then
        -- The bow point is that way ahead: the direction of travel is the normal turned back by a quarter.
        if age > LIFE then age = LIFE end
        local fade, out, strong = Fade[age], width * .3 + spread * age, power * FOAMY
        strong = strong * fade
        local bfx, bfy, box, boy = bx + nz * bow, by - nx * bow, nx * out, nz * out
        -- a bow wave: half its width, its height and its foam, and then the strip's
        local bw, bh, bf = min(WIDEST, (3 + width * .08 + age * .06) * WIDE), min(1, ARM_HEIGHT * strong * Arm[age]), min(1, ARM_FOAM * strong * Foam[age] * rough)
        local nw, nh, nf = min(WIDEST, (width * (.28 + .4 * (1 - fade)) + 2) * WIDE), min(1, MID_HEIGHT * strong * fade * rough), min(1, MID_FOAM * strong * fade * rough)
        if ax and joined and ah + bh > .004 and abs(bx - ax) + abs(by - ay) > 1 then
          if pieces + 3 > MAX_WAKES then return end
          piece(ax, ay, bx, by, mw, nw, mh, nh, mf, nf)
          piece(afx + aox, afy + aoy, bfx + box, bfy + boy, aw, bw, ah, bh, af, bf)
          piece(afx - aox, afy - aoy, bfx - box, bfy - boy, aw, bw, ah, bh, af, bf)
        end
        ax, ay, afx, afy, aox, aoy, aw, ah, af, mw, mh, mf = bx, by, bfx, bfy, box, boy, bw, bh, bf, nw, nh, nf
      else
        ax = nil
      end
      aSeen = seen
    end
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
  WIDE, FOAMY = upTo(.9, 1.5, 1.35), upTo(1.4, 2.4, 2.15)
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
    if t.near then wanted = wanted + 3 * t.count end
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
    Fx.wakes(AX, AY, BX, BY, WA, WB, HA, HB, FA, FB, Slopify.room("wakes", pieces))
  end)
end
