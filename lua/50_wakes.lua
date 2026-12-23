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

-- One end of a piece on the screen: the middle, the normal, the bow point's place, and the sizes at its age.
local function cross(t, x, z, nx, nz, age, power, spread, rough, sea)
  age = math.min(age, LIFE)
  local fade = 1 - age / LIFE
  local sx, sy = Slopify.screen(x, z, sea)
  local bow = t.length * .42
  -- the direction of travel is the normal turned back by a quarter
  local fx, fy = sx + nz * bow, sy - nx * bow
  local out = t.width * .3 + spread * age
  local strong = power * fade * FOAMY
  return sx, sy, fx, fy, nx * out, nz * out,
    math.min(WIDEST, (3 + t.width * .08 + age * .06) * WIDE),                                     -- half width of a bow wave
    math.min(1, ARM_HEIGHT * strong * fade ^ .5),
    math.min(1, ARM_FOAM * strong * fade ^ 2 * rough),
    math.min(WIDEST, (t.width * (.28 + .4 * (1 - fade)) + 2) * WIDE),                             -- half width of the strip
    math.min(1, MID_HEIGHT * strong * fade * rough),
    math.min(1, MID_FOAM * strong * fade * rough)
end

local function draw(t, tick, sea, stride)
  local reach = t.length + t.width + MAX_SPREAD * LIFE + 40
  local Visible = Slopify.visible
  local ax, ay, afx, afy, aox, aoy, aw, ah, af, mw, mh, mf      -- the end before this one, nil for none
  for k = 0, t.count do
    local i = (t.first + k) % SAMPLES + 1
    local head = k == t.count
    local joined = head or not t.gap[i]
    -- with too many boats only every second (fourth, ...) sample counts, always the same ones; ends of a line always do
    local after = k + 1 < t.count and t.gap[(t.first + k + 1) % SAMPLES + 1]
    if head or not joined or after or k == 0 or t.number[i] % stride == 0 then
      local bx, by, bfx, bfy, box, boy, bw, bh, bf, nw, nh, nf
      if head then
        bx, by, bfx, bfy, box, boy, bw, bh, bf, nw, nh, nf =
          cross(t, t.hx, t.hz, t.hnx, t.hnz, tick - t.seen, t.hpower, t.hspread, t.hrough, sea)
      else
        bx, by, bfx, bfy, box, boy, bw, bh, bf, nw, nh, nf =
          cross(t, t.x[i], t.z[i], t.nx[i], t.nz[i], tick - t.born[i], t.power[i], t.spread[i], t.rough[i], sea)
      end
      if ax and joined and ah + bh > .004 and math.abs(bx - ax) + math.abs(by - ay) > 1
        and (Visible(ax, ay, reach) or Visible(bx, by, reach)) then
        if pieces + 3 > MAX_WAKES then return end
        piece(ax, ay, bx, by, mw, nw, mh, nh, mf, nf)
        piece(afx + aox, afy + aoy, bfx + box, bfy + boy, aw, bw, ah, bh, af, bf)
        piece(afx - aox, afy - aoy, bfx - box, bfy - boy, aw, bw, ah, bh, af, bf)
      end
      ax, ay, afx, afy, aox, aoy, aw, ah, af, mw, mh, mf = bx, by, bfx, bfy, box, boy, bw, bh, bf, nw, nh, nf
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
