-- Slop 101: the slider's hidden notch past its end. Lights sweep the ground like a disco's, the picture's colours turn, explosions
-- throw confetti and every unit has a lens flare. All else is at 110. This script is always on, and idle below that.
local N = Slopify
local LAMPS = 18
local LAMP_RADIUS, LAMP_BRIGHT = 190, 2.2
local LAMP_SPEED = .013       -- radians a tick, about: a place is swept less than once a second
local HUE_TURN = 540          -- ticks in which the picture's colours go around once
local SATURATION = 1.35
local MOST_PAPERS = 60        -- pieces of confetti a tick
local GLINT, GLINT_BRIGHT = 70, .5      -- the size and strength of a unit's flare

local function on() return N.level > 100 end

local function rnd(from, to) return from + (to - from) * math.random() end

-- A full colour of the rainbow, `turn` from 0 to 1.
local function rainbow(turn)
  local a, cos = 2 * math.pi * turn, math.cos
  return .5 + .5 * cos(a), .5 + .5 * cos(a + 4.19), .5 + .5 * cos(a + 2.09)
end

local function confetti(b, n)
  for i = 1, n do
    local turn, way = rnd(0, 2 * math.pi), rnd(.3, 3)
    local vx, vz = math.cos(turn) * way, math.sin(turn) * way
    local r, g, c = rainbow(math.random())
    if i % 3 == 0 then
      N.shard(b.x, b.z, b.h + 4, vx, vz, rnd(3, 7), rnd(2.5, 4.5), math.random(90, 160), r, g, c, 0)
    else
      local high = rnd(20, 60 + math.min(140, b.size * .5))
      N.flake(b.x + vx * 8, b.z + vz * 8, b.h + high, vx * .4, vz * .4, rnd(.4, .9), rnd(2.5, 5), math.random(120, 260), r, g, c)
    end
  end
end

N.on("frame", "slop101", function()
  if not on() then return end
  local left, blasts = MOST_PAPERS, N.blasts()
  for i = 1, #blasts do
    local b = blasts[i]
    if not b.papers and N.tick - b.born < 8 and not b.splash and not b.own and left > 0 then
      local n = math.min(left, 5 + b.size // 8)
      left, b.papers = left - n, true
      confetti(b, n)
    end
  end
end)

N.on("draw2", "slop101", function()
  if not on() then return end
  local tick, sin = N.tick, math.sin
  if Paint.grade then Paint.grade {hue = tick % HUE_TURN / HUE_TURN * 2 * math.pi, saturation = SATURATION} end

  for i = 1, LAMPS do
    local speed = LAMP_SPEED * (.7 + i % 5 * .15)
    local x = N.left + N.width * (.5 + .55 * sin(tick * speed + i * 2.4))
    local y = N.top + N.height * (.5 + .55 * sin(tick * speed * .83 + i * 4.1))
    local r, g, b = rainbow(i / LAMPS * 3)
    N.light(x, y, LAMP_RADIUS, r * LAMP_BRIGHT, g * LAMP_BRIGHT, b * LAMP_BRIGHT, N.ground((x + N.scrollX - N.left) // 1, (y + N.scrollY - N.top) // 1) or 0)
  end

  local units = N.units()
  for i = 1, units.n do
    local x, y = N.screen(units.x[i], units.z[i], units.y[i] + 14)
    local r, g, b = rainbow(units.id[i] * .137 + tick / 300)
    N.flare(x, y, GLINT, GLINT_BRIGHT * (.8 + .2 * sin(tick * .1 + units.id[i])), .4 + .6 * r, .4 + .6 * g, .4 + .6 * b)
  end
end)
