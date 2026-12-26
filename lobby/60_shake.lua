-- Shake and tilt: a blast in sight, a big gun or a combo's word throws the whole view about in a spasm: a few hard kicks to and fro,
-- one a tick, that die away. Between two spasms the view is exactly still.
--
-- A bright thing that jumps back and forth over a place flashes there. So a spasm is short, and after it comes a rest. What it took has
-- to wear off as well: in a crowded battle only what is stronger than the last few starts the next one.
if not Paint.shake then return end

-- How far a kick of strength 1 throws and turns the view, at level 0 and at 100. In big battles these keep to 3 large flashes a second.
local PIXELS = {8, 70}
local ANGLE = {.8, 7.5}             -- degrees
local TICKS = 6                     -- how long a spasm lasts; one more makes it 4 flashes
local RESTS = {33, 53}             -- the ticks after it in which none begins, each time others: an even beat would feel like a machine
local LEAST = .3                    -- a weaker blast starts none
local WEAR, MEND = .5, .02          -- how much stronger the next must be, as a part of the last, and what of that goes in a tick
local BIG = 120                     -- the size in pixels of a blast of strength 1, near the middle of the view
local HUGE = 2                      -- the most, for a nuke or a commander
local LONGER = 4                    -- ticks that a huge one lasts longer
local MAX_PIXELS, MAX_ANGLE = 96, .2     -- what Paint.shake takes
local EDGE = 1.25                   -- an explosion this many half views from the middle isn't felt
-- How strong a gun's shot is by kind, at level 0 and at 100.
local GUNS = {[0] = {0, .12}, {0, .2}, {.05, .3}, {0, .2}, {.05, .35}, {0, .04}, {0, 0}, {.04, .3}}

local function held(v, most) return math.max(-most, math.min(most, v)) end

-- How much a place is felt, by how near it is to the middle of the view, and its side, -1 to 1 along each axis.
local function nearness(x, z, h)
  local sx, sy = Slopify.screen(x, z, h)
  local u = (sx - Slopify.left) / Slopify.width * 2 - 1
  local v = (sy - Slopify.top) / Slopify.height * 2 - 1
  local d = math.max(math.abs(u), math.abs(v))
  if d >= EDGE then return 0, 0, 0 end
  local near = d <= 1 and 1 - .5 * d or .5 * (EDGE - d) / (EDGE - 1)
  return near, held(u, 1), held(v, 1)
end

-- ---- spasms

local began, strength, lasts, rest = -1000, 0, 0, 0       -- the last one
local now = {0, 0, 0}                -- what throws the view in this frame
local worn, word = 0, 0

-- A combo's word hits, with about that many pixels.
function Slopify.knock(y) word = math.min(1, .35 + y / Slop(12, 60)) end

-- The strongest thing that is felt in this tick.
local function strongest(tick)
  local most = word
  word = 0
  local all = Slopify.blasts()
  for i = 1, #all do
    local b = all[i]
    -- the picture grows at first
    if b.size > b.felt then
      if not b.late and tick - b.born < 15 then
        most = math.max(most, nearness(b.x, b.z, b.h) * (b.splash and .5 or 1) * math.min(HUGE, (b.size / BIG) ^ .8))
      end
      b.felt = b.size
    end
  end
  local fired, count = Slopify.fired()
  for i = 1, count do
    local f = fired[i]
    local g = GUNS[f.kind]
    if g then most = math.max(most, Slop(g[1], g[2]) * (nearness(f.x, f.z, f.h))) end
  end
  return most
end

local function spasm(tick)
  if Slopify.steps > 0 then
    worn = math.max(0, worn - MEND * Slopify.steps)
    if tick < began then began = -1000 end
    local most = strongest(tick)
    -- a much stronger one doesn't wait for the rest to end
    if most >= LEAST + worn and (tick >= began + lasts + rest or most > 1.6 * strength) then
      began, strength, worn = tick, most, WEAR * most
      lasts = TICKS + math.floor(LONGER * math.max(0, most - .8) + .5)
      rest = math.floor(RESTS[1] + (RESTS[2] - RESTS[1] + 1) * Slopify.noise(tick * 31 + 7, 3))
    end
  end
  local age = tick - began
  if age >= lasts or Slopify.still then return end
  -- to and fro, about along one line
  local noise, seed = Slopify.noise, began * 31 + 7
  local kick = strength * (1 - age / lasts) ^ 1.2 * (age % 2 == 0 and 1 or -1)
  local way = 2 * math.pi * noise(seed, 1) + 1.6 * (noise(seed, 10 + age) - .5)
  local far, turn = kick * Slop(PIXELS[1], PIXELS[2]), kick * math.rad(Slop(ANGLE[1], ANGLE[2]))
  turn = turn * (noise(seed, 2) < .5 and 1 or -1) * (.6 + .8 * noise(seed, 30 + age))
  now[1], now[2], now[3] = held(far * math.cos(way), MAX_PIXELS), held(far * math.sin(way), MAX_PIXELS), held(turn, MAX_ANGLE)
  Paint.shake(now[1], now[2], now[3])
end

-- How far to move a box (left, top, right, bottom, from the view's middle) so that a spasm throws no part of it out of the view. btm
-- turns the picture, moves it, and enlarges it until no bare edge shows.
function Slopify.inside(x0, y0, x1, y1)
  local x, y, turn = now[1], now[2], now[3]
  if x == 0 and y == 0 and turn == 0 then return 0, 0 end
  local s, c, hx, hy, size = math.sin(turn), math.cos(turn), Slopify.width / 2, Slopify.height / 2, 1
  for i = -1, 1, 2 do
    for j = -1, 1, 2 do
      local dx, dy = i * hx - x, j * hy - y
      size = math.max(size, math.abs(c * dx + s * dy) / hx, math.abs(c * dy - s * dx) / hy)
    end
  end
  -- the box as it shows: its middle and half its size
  local mx, my, w, h = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
  local u, v = x + size * (c * mx - s * my), y + size * (s * mx + c * my)
  local du = held(u, math.max(0, hx - size * (c * w + math.abs(s) * h))) - u
  local dv = held(v, math.max(0, hy - size * (c * h + math.abs(s) * w))) - v
  return (c * du + s * dv) / size, (c * dv - s * du) / size
end

-- ---- the commander's drop: a tremor and springs, approved as they are
--
-- Blasts add to a "trauma" from 0 to 1 that dies away. The view trembles by its square, in smooth noise over the ticks, and each blast
-- also gives it a knock away from its side, which springs back.
local FAST, SLOW = 3, 13            -- ticks between the noise's turning points: a rattle on a sway
local STIFF, DAMP = .4, .38         -- of the springs, per tick
local REST = .004                   -- below this a spring is at rest
local trauma, habit = 0, 0          -- habit: how much it has shaken of late, for a long battle to be milder than one blast
local springs = {{at = 0, v = 0}, {at = 0, v = 0}, {at = 0, v = 0}}      -- x, y, angle

-- Smooth noise from -1 to 1, its own for each channel.
local function wave(channel, tick, period)
  local k, t = tick // period, tick % period / period
  local a, b = Slopify.noise(k, channel), Slopify.noise(k + 1, channel)
  return 2 * (a + (b - a) * t * t * (3 - 2 * t)) - 1
end

local function tremble(channel, tick) return .6 * wave(channel, tick, FAST) + .4 * wave(channel + 50, tick, SLOW) end

local function blasts(tick)
  local full = Slop(260, 110)       -- the size in pixels that is felt in full
  local all = Slopify.blasts()
  for i = 1, #all do
    local b = all[i]
    -- the picture grows at first, so what is felt is what its size gained since the frame before
    if b.size > b.felt then
      if not b.late and tick - b.born < 15 then
        local near, u, v = nearness(b.x, b.z, b.h)
        local part = near * (b.splash and .5 or 1)
        local add = part * (math.min(1, b.size / full) ^ 1.3 - math.min(1, b.felt / full) ^ 1.3)
        trauma = trauma + add * (1 - trauma)
        -- away from the blast, and one on the right turns the view against the clock; near the middle it may go either way
        local chance = .7 * Slopify.noise(b.born, b.x) - .35
        springs[1].v = springs[1].v - (u + chance) * add
        springs[2].v = springs[2].v - (v + chance) * add
        springs[3].v = springs[3].v - (u + chance) * add
      end
      b.felt = b.size
    end
  end
end

local function guns()
  local most = Slop(.3, .85)        -- the trauma guns alone can bring it to
  local fired, count = Slopify.fired()
  for i = 1, count do
    local f = fired[i]
    local g = GUNS[f.kind]
    if g and trauma < most then trauma = math.min(most, trauma + Slop(g[1], g[2]) * (nearness(f.x, f.z, f.h))) end
  end
end

local function pass(steps)
  local decay = Slop(.045, .022)
  for _ = 1, steps do
    trauma = math.max(0, trauma - decay)
    habit = habit + (trauma - habit) * .02
    for _, s in ipairs(springs) do
      s.v = s.v - STIFF * s.at - DAMP * s.v
      s.at = held(s.at + s.v, 1)
      if math.abs(s.at) < REST and math.abs(s.v) < REST then s.at, s.v = 0, 0 end
    end
  end
end

local function drop(tick)
  if Slopify.steps > 0 then
    pass(Slopify.steps)
    blasts(tick)
    guns()
  end
  local x, y, turn = springs[1].at, springs[2].at, springs[3].at
  -- While the panel is open the view holds still: the pointer is that of the picture before the shake, and would miss the panel.
  if Slopify.still or trauma == 0 and x == 0 and y == 0 and turn == 0 then return end
  local tremor = trauma * trauma * (1 - Slop(.6, .1) * habit)
  local pixels, angle = Slop(6, 70), math.rad(Slop(.6, 9))
  local function part(channel, knock, most) return most * held(2.2 * tremor * tremble(channel, tick) + .7 * knock, 1) end
  Paint.shake(held(part(1, x, pixels), MAX_PIXELS), held(part(2, y, pixels), MAX_PIXELS), held(part(3, turn, angle), MAX_ANGLE))
end

Slopify.on("draw", "shake", function()
  now[1], now[2], now[3] = 0, 0, 0
  if Slopify.dropping then drop(Slopify.tick) else spasm(Slopify.tick) end
end)
