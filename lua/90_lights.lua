-- Hands the frame's queued lights to Fx, after every script that makes some.
--
-- Lights add up, so many in one place would burn out to white: each is dimmed by how much light there is around it, and all by
-- how much there is on the whole view. When there are too many altogether, the weakest are left out.
local MAX_LIGHTS = 800    -- in a frame, of the 1024 there may be
local CELL = 32           -- pixels: how near "around it" is
local LAYERS = 25         -- how many times over the lights may cover the view: more cost too much to draw, so all get smaller

local sums, value = {}, {}
local Cell, U, V = {}, {}, {}      -- each light's cell, and how far to the next it is
local x, y, h, radii, red, green, blue = {}, {}, {}, {}, {}, {}, {}      -- the lights shown, as Fx.lights takes them

Nano.on("draw", "lights", function()
  local n = Nano.lights
  if n == 0 then return end
  local sums, value = sums, value
  local x, y, h, radii, red, green, blue = x, y, h, radii, red, green, blue
  local X, Y, H, R = Nano.lx, Nano.ly, Nano.lh, Nano.lr
  local Red, Green, Blue, Peak, Weight = Nano.lred, Nano.lgreen, Nano.lblue, Nano.lpeak, Nano.lweight
  local min, floor = math.min, math.floor
  local enough = Slop(1.2, 2.4)        -- the light in one place from which lights are dimmed
  local bright = Slop(.35, .9)      -- and the mean light of the whole view from which all are, for many wide ones

  local level, room = -1, 0
  if n > MAX_LIGHTS then
    for i = 1, n do value[i] = Weight[i] and 63 or min(62, Peak[i] * R[i] * .25) end
    level, room = Nano.cut(value, n, MAX_LIGHTS)
  end

  -- The light of each cell of a coarse grid, each light shared by the four cells around it so that nothing jumps when it moves.
  local wide = Nano.width // CELL + 48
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
    local d = c + wide
    sums[c] = (sums[c] or 0) + p * (1 - u)
    sums[c + 1] = (sums[c + 1] or 0) + p * u
    sums[d] = (sums[d] or 0) + q * (1 - u)
    sums[d + 1] = (sums[d + 1] or 0) + q * u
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
      local c, u, v = cells[i], us[i], vs[i]
      local around = (sums[c] * (1 - u) + sums[c + 1] * u) * (1 - v) + (sums[c + wide] * (1 - u) + sums[c + wide + 1] * u) * v
      local dim = around > enough and enough / around or 1
      total = total + Peak[i] * dim * R[i] * R[i]
      shown = shown + 1
      x[shown], y[shown], h[shown], radii[shown] = X[i], Y[i], H[i], R[i]
      red[shown], green[shown], blue[shown] = Red[i] * dim, Green[i] * dim, Blue[i] * dim
    end
  end

  local view = Nano.width * Nano.height
  local mean = total / view                             -- about: a light's falloff makes up for pi
  local all = mean > bright and bright / mean or 1
  local layers = 3.14 * area / view * shown / n
  local small = layers > LAYERS and (LAYERS / layers) ^ .5 or 1
  if all < 1 or small < 1 then
    for i = 1, shown do
      radii[i], red[i], green[i], blue[i] = radii[i] * small, red[i] * all, green[i] * all, blue[i] * all
    end
  end
  Fx.lights(x, y, radii, red, green, blue, h, shown)
end)
