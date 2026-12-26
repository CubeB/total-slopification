-- What the effects change in the game's own drawing of units and features, where btm lets a script do that (Look, specs/client-lua.md): the
-- commander that falls, trees that fall over, plants in the wind, and what is being built as glass of a colour. Without it the painter
-- does what it can (03_paint.lua). It needs btm's renderer on the graphics adapter, but not the player's leave for shaders.
local N = Slopify
if not (N.painted and Look and Look.features) then return end

local max, min, sin, cos, sqrt, abs, pi = math.max, math.min, math.sin, math.cos, math.sqrt, math.abs, math.pi

-- For the first frame it isn't known yet, and it is taken to work.
function N.looks() return Look.state() ~= "unavailable" end
N.lifted = {}             -- [unit] = how high it is drawn over its place in this frame
N.toppled = nil           -- what Paint.topples was asked for in this frame

local still = {}          -- the cells, cx << 16 | cz, whose tree is falling or lies
local wind, gusts = nil, {}
local forget = N.forget
function N.forget()
  forget()
  if next(N.lifted) then N.lifted = {} end
  if next(still) then still = {} end
  if #gusts > 0 then gusts = {} end
  wind, N.toppled = nil, nil
end

-- Has `look` do it where btm can; else what was there before. The painter has nothing for a gust.
local function nothing() end
local function instead(name, look)
  local before = Paint[name] or nothing
  Paint[name] = function(...)
    if N.looks() then return look(before, ...) end
    return before(...)
  end
end

instead("lift", function(_, unit, up)
  N.lifted[unit] = up
  Look.unit(unit, {up = up})
end)

local CHARRED = .73       -- how much darker one that is burnt through is
instead("topples", function(_, cx, cz, angle, heading, burnt, n)
  N.toppled = {cx = cx, cz = cz, angle = angle, heading = heading, burnt = burnt, n = n}
  local xs, zs, dark = {}, {}, {}
  for i = 1, n do
    xs[i], zs[i], dark[i] = cx[i], cz[i], burnt[i] * CHARRED
    still[cx[i] << 16 | cz[i]] = true
  end
  -- (the ashes that one may leave are half transparent, and have its shape all the same)
  Look.features(xs, zs, {lean = angle, toward = heading, red = 0, green = 0, blue = 0, tint = dark, solid = 1})
end)

-- ---- what is being built: drawn whole, and as glass from where it is built to

local GLASS, SHADED = .39, .872      -- how much of it hides what is behind, and how much its faces' own light shows in it
instead("build", function(before, unit, strength, r, g, b)
  local v = N.units()
  local part = min(1, strength)
  for i = 1, part > 0 and v.n or 0 do
    if v.id[i] == unit then
      local built = v.built and v.built[i] / 1000 or 0
      if built < 1 then
        local top, alpha = max(1, r, g, b), 1 - (1 - GLASS) * part
        Look.unit(unit, {split = built, aboveRed = r / top, aboveGreen = g / top, aboveBlue = b / top, aboveTint = GLASS * part / alpha, aboveShade = SHADED,
          aboveAlpha = alpha, solid = 1})
      end
      break
    end
  end
  before(unit, strength, r, g, b)
end)

-- ---- the wind in the plants

instead("wind", function(before, strength, heading)
  wind = {strength, heading}
  before(strength, heading)
end)
instead("gust", function(before, x, y, radius, width, strength)
  if strength > 0 then gusts[#gusts + 1] = {x, y, radius, max(1, width), strength} end
  before(x, y, radius, width, strength)
end)

local MOST = 48           -- pixels that a plant's top moves
local LEAST = .25         -- less isn't seen
local LOW, HIGH = 12, 96  -- pixels: a plant's height counts as no less and no more
local EVERY = 10          -- ticks between two looks at the map's plants
local AROUND = 160        -- pixels around the view in which they are looked for
local plant = {}          -- [type] = its height, or false for what is no plant
local plants, count, lookedAt, atX, atZ = {}, 0, nil, 0, 0

local function heightOf(type)
  local h = plant[type]
  if h == nil then
    local d = FeatureDefs[type]
    h = false
    for word in (d and d.category or ""):gmatch("%S+") do
      if word == "trees" or word == "foliage" then h = max(LOW, min(HIGH, d.height or 0)) end
    end
    plant[type] = h
  end
  return h
end

local function lookAround(view)
  local sx, sz = view.scrollX, view.scrollZ
  if lookedAt and N.tick >= lookedAt and N.tick < lookedAt + EVERY and abs(sx - atX) + abs(sz - atZ) < AROUND / 2 then return end
  lookedAt, atX, atZ = N.tick, sx, sz
  local v = View.features({"type", "cx", "cz", "x", "y", "z"})
  local types, xs, ys, zs = v.type, v.x, v.y, v.z
  local x0, x1, z0, z1 = sx - AROUND, sx + view.viewW + AROUND, sz - AROUND, sz + view.viewH + 2 * AROUND
  count = 0
  for i = 1, v.n do
    local x, z = xs[i], zs[i]
    if x > x0 and x < x1 and z > z0 and z < z1 then
      local h = heightOf(types[i])
      if h then
        local cx, cz = v.cx[i], v.cz[i]
        -- each has a time of its own
        local own = (cx * 0x9e3779b1 + cz * 0x85ebca77) & 0xffffffff
        own = (own ~ own >> 15) % 1024
        count = count + 1
        local p = plants[count]
        if not p then
          p = {}
          plants[count] = p
        end
        p[1], p[2], p[3], p[4], p[5], p[6], p[7] = cx, cz, x, z - ys[i] / 2, h, own / 1024 * 2 * pi, 1 + own / 8192
      end
    end
  end
end

-- How far each plant's top is to the right in this frame. A wind up or down the screen moves the tops to the sides too, but less.
local function sway()
  if not N.looks() or not (wind and wind[1] > 0) and #gusts == 0 then return end
  local view, time = N.view, N.tick / 30
  lookAround(view)
  local ox, oy = view.viewX - view.scrollX, view.viewY - view.scrollZ
  local strength, along, down, side = 0, 0, 0, 0
  if wind then
    strength, along, down = wind[1] * .08, cos(wind[2]), sin(wind[2])
    side = along < 0 and min(-.3, along) or max(.3, along)
  end
  local cxs, czs, to, n = {}, {}, {}, 0
  for i = 1, count do
    local p = plants[i]
    local x, y, h, far = p[3] + ox, p[4] + oy, p[5], 0
    if strength > 0 then
      local phase, t = p[6], time * p[7]
      far = strength * h * side * (.4 + .6 * sin(1.7 * t - (x * along + y * down) / 160 + .5 * phase) + .3 * sin(4.1 * t + phase))
    end
    for k = 1, #gusts do
      local g = gusts[k]
      local dx, dy = x - g[1], y - g[2]
      local away = sqrt(dx * dx + dy * dy)
      local near = 1 - abs(away - g[3]) / g[4]
      if near > 0 then far = far + g[5] * h * .5 * near * near * (3 - 2 * near) * dx / max(1, away) end
    end
    if (far > LEAST or far < -LEAST) and not still[p[1] << 16 | p[2]] then
      n = n + 1
      cxs[n], czs[n], to[n] = p[1], p[2], max(-MOST, min(MOST, far))
    end
  end
  if n > 0 then Look.features(cxs, czs, {bendX = to}) end
end
N.on("over", "looks", sway)
