-- Muzzle flares: a flash where a gun has just fired. Slop(a, b) is a value from level 0 to level 100 (02_slop.lua).
local MAX = 256           -- flares alive at once; the oldest give way
-- The halo's radius in pixels by shot kind, before the slop. Bombs are dropped, not fired.
local SIZE = {[0] = 42, 48, 50, 40, 64, 26, 0, 54}

local flares, nextFlare = {}, 0

local function add(fired, tick)
  local size = SIZE[fired.kind] or 0
  if size == 0 then return end
  nextFlare = nextFlare % MAX + 1
  local f = flares[nextFlare] or {}
  flares[nextFlare] = f
  f.x, f.z, f.h, f.born = fired.x, fired.z, fired.h, tick
  f.size = size * (.85 + .3 * math.random())
  f.r, f.g, f.b = Slopify.colour(fired.shot)
  f.seed = Slopify.isBeam(fired.shot) and 0 or fired.shot.weapon + 1      -- 0: a beam's flare keeps the beam's colour
end

Slopify.on("draw", "flares", function()
  local tick = Slopify.tick
  local fired, count = Slopify.fired()
  for i = 1, count do add(fired[i], tick) end

  local life = math.floor(Slop(6, 11))                      -- ticks
  local wide, haloLight, coreLight = Slop(1.35, 3.6), Slop(.7, 1.6), Slop(.9, 2)
  for i = 1, #flares do
    local f = flares[i]
    local age = tick - f.born
    if age >= 0 and age < life then
      local x, y = Slopify.screen(f.x, f.z, f.h)
      local fade = (1 - age / life) ^ 2
      local halo, core = haloLight * fade, coreLight * fade
      local r, g, b = f.r, f.g, f.b
      if f.seed > 0 then r, g, b = Slopify.wild(r, g, b, f.seed) end
      Slopify.light(x, y, f.size * wide * (1 + .12 * age), r * halo, g * halo, b * halo, f.h)
      Slopify.light(x, y, f.size * wide * .3, core, core * .82, core * .5, f.h)
    end
  end
end)
