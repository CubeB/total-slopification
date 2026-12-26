-- Hands the frame's queued lights and shockwaves to Paint, after every script that makes some.
--
-- Lights add up, so many in one place would burn out to white: each is dimmed by how much light there is around it, and all by
-- how much there is on the whole view. When there are too many altogether, the weakest are left out.
local MAX_LIGHTS = 800    -- in a frame, of the 1024 there may be
local CELL = 32           -- pixels: how near "around it" is
local WIDE = 150          -- pixels: the radius of a light that counts as large, by half; from NARROW of it on it does a little, and all of it as far past it
local NARROW = .7
local LAYERS = 25         -- how many times over the lights may cover the view: more cost too much to draw, so all get smaller

local sums, value = {}, {}
local Cell, U, V = {}, {}, {}      -- each light's cell, and how far to the next it is
local x, y, h, radii, red, green, blue = {}, {}, {}, {}, {}, {}, {}      -- the lights shown, as Paint.lights takes them
local peaks, larges = {}, {}       -- and how strong each is, and how much of it counts as large, 0 to 1

Slopify.on("last", "lights", function()
  local n = Slopify.lights
  if n == 0 then return end
  local sums, value = sums, value
  local x, y, h, radii, red, green, blue = x, y, h, radii, red, green, blue
  local X, Y, H, R = Slopify.lx, Slopify.ly, Slopify.lh, Slopify.lr
  local Red, Green, Blue, Peak, Weight = Slopify.lred, Slopify.lgreen, Slopify.lblue, Slopify.lpeak, Slopify.lweight
  local min, floor = math.min, math.floor
  local enough = Slop(1.2, 2.4)        -- the light in one place from which lights are dimmed
  local bright = Slop(.35, .9)      -- and the mean light of the whole view from which all are, for many wide ones

  local level, room = -1, 0
  if n > MAX_LIGHTS then
    for i = 1, n do value[i] = Weight[i] and 63 or min(62, Peak[i] * R[i] * .25) end
    level, room = Slopify.cut(value, n, MAX_LIGHTS)
  end

  -- The light of each cell of a coarse grid, each light shared by the four cells around it so that nothing jumps when it moves.
  local wide = Slopify.width // CELL + 48
  for k in pairs(sums) do sums[k] = nil end
  local area = 0
  local cells, us, vs = Cell, U, V
  for i = 1, n do
    local gx, gy, radius = X[i] / CELL + 16, Y[i] / CELL + 16, R[i]
    local cx, cy = gx // 1, gy // 1
    local c, u, v = (cy * wide + cx) // 1 | 0, gx - cx, gy - cy
    cells[i], us[i], vs[i] = c, u, v
    area = area + radius * radius
    local p, weight = Peak[i], Weight[i]
    if weight then p = p * weight elseif radius < CELL then p = p * radius / CELL end
    local q = p * v
    p = p - q
    local pu, qu, d = p * u, q * u, c + wide
    sums[c], sums[c + 1] = (sums[c] or 0) + p - pu, (sums[c + 1] or 0) + pu
    sums[d], sums[d + 1] = (sums[d] or 0) + q - qu, (sums[d + 1] or 0) + qu
  end

  local total, shown = 0, 0
  for i = 1, n do
    local show = true
    if level >= 0 then
      local l = floor(value[i])
      show = l > level or l == level and room > 0
      if l == level then room = room - 1 end
    end
    if show then
      local c, u, v, radius, peak = cells[i], us[i], vs[i], R[i], Peak[i]
      local d = c + wide
      local around = (sums[c] * (1 - u) + sums[c + 1] * u) * (1 - v) + (sums[d] * (1 - u) + sums[d + 1] * u) * v
      shown = shown + 1
      x[shown], y[shown], h[shown], radii[shown] = X[i], Y[i], H[i], radius
      if around > enough then
        local dim = enough / around
        peak = peak * dim
        red[shown], green[shown], blue[shown] = Red[i] * dim, Green[i] * dim, Blue[i] * dim
      else
        red[shown], green[shown], blue[shown] = Red[i], Green[i], Blue[i]
      end
      peaks[shown] = peak
      total = total + peak * radius * radius
    end
  end

  local view = Slopify.width * Slopify.height
  local mean = total / view                             -- about: a light's falloff makes up for pi
  local all = mean > bright and bright / mean or 1
  local layers = 3.14 * area / view * shown / n
  local small = layers > LAYERS and (LAYERS / layers) ^ .5 or 1
  -- and the large ones together don't flash too often
  -- (one that grows past that size mustn't jump, so it comes to count bit by bit)
  local hard = Slopify.shaded()         -- all or nothing with the shaders: so it was made for them
  local from, sum = WIDE / small * (hard and 1 or NARROW), 0
  local over = 2 * (WIDE / small - from)
  for i = 1, shown do
    local radius = radii[i]
    local part = radius > from and (hard and 1 or min(1, (radius - from) / over)) or 0
    larges[i] = part
    sum = sum + part * peaks[i] * radius * radius
  end
  local held = Slopify.steady("lights", sum * all * small * small / view)
  if all < 1 or small < 1 or held < 1 then
    for i = 1, shown do
      local radius = radii[i]
      local part = all * (1 - larges[i] * (1 - held))
      radii[i], red[i], green[i], blue[i] = radius * small, red[i] * part, green[i] * part, blue[i] * part
    end
  end
  Paint.lights(x, y, radii, red, green, blue, h, shown)
end)

local MOST_RINGS = 64
Slopify.on("last", "rings", function()
  local X, Y, Radius, Width, Strength = Slopify.gx, Slopify.gy, Slopify.gr, Slopify.gw, Slopify.gs
  if Slopify.rings == 0 then return end
  local level, room = Slopify.cut(Strength, Slopify.rings, MOST_RINGS)
  for i = 1, Slopify.rings do
    local l = math.min(63, math.floor(Strength[i]))
    if l == level then room = room - 1 end
    if l > level or l == level and room >= 0 then Paint.ring(X[i], Y[i], Radius[i], Width[i], Strength[i]) end
  end
end)

-- Flashes that N.mayFlash let begin; the slop level never makes one whiter than this.
local WHITEST = .85
Slopify.on("last", "flash", function()
  if Slopify.flashes > 0 and Paint.grade then
    Paint.grade {flash = {Slopify.whiteR, Slopify.whiteG, Slopify.whiteB, math.min(WHITEST, Slopify.flashes)}}
  end
end)
