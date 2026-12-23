-- Shake and tilt: explosions in sight, and big guns a little, throw the whole view about.
--
-- They add to a "trauma" from 0 to 1 that dies away. The view trembles by its square, in smooth noise over the ticks, and each
-- explosion also gives it a knock away from its side, which springs back. With neither left the view is exactly still.
if not Fx.shake then return end

local FAST, SLOW = 3, 13            -- ticks between the noise's turning points: a rattle on a sway
local MAX_PIXELS, MAX_ANGLE = 96, .2     -- what Fx.shake takes
local STIFF, DAMP = .4, .38         -- of the springs, per tick
local REST = .004                   -- below this a spring is at rest
local EDGE = 1.25                   -- an explosion this many half views from the middle isn't felt
-- How much a gun's shot adds by kind, at level 0 and at 100. At 0 only shells and lightning do.
local GUNS = {[0] = {0, .12}, {0, .2}, {.05, .3}, {0, .2}, {.05, .35}, {0, .04}, {0, 0}, {.04, .3}}

local trauma, habit = 0, 0          -- habit: how much it has shaken of late, for a long battle to be milder than one blast
local springs = {{at = 0, v = 0}, {at = 0, v = 0}, {at = 0, v = 0}}      -- x, y, angle

local function held(v, most) return math.max(-most, math.min(most, v)) end

-- Smooth noise from -1 to 1, its own for each channel.
local function wave(channel, tick, period)
  local k, t = tick // period, tick % period / period
  local a, b = Slopify.noise(k, channel), Slopify.noise(k + 1, channel)
  return 2 * (a + (b - a) * t * t * (3 - 2 * t)) - 1
end

local function tremble(channel, tick) return .6 * wave(channel, tick, FAST) + .4 * wave(channel + 50, tick, SLOW) end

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

Slopify.on("draw", "shake", function()
  local tick = Slopify.tick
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
  Fx.shake(held(part(1, x, pixels), MAX_PIXELS), held(part(2, y, pixels), MAX_PIXELS), held(part(3, turn, angle), MAX_ANGLE))
end)
