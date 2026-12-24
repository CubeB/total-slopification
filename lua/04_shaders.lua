-- The soft things by the mod's own shaders (shaders/*.wgsl), where btm runs them: lights and their halo, smoke, what bends the picture, water and
-- grass, flares and colours. Each takes the place of the painter's dots while it runs, and the dots are back in the frame in which it doesn't:
-- the player hasn't allowed shaders, or btm has switched it off. A zoomed view has them too, in its own pixels. The interface is btm's specs/client-lua.md, section 4.16.
--
-- A mod has shaders only when it is packed with them (tools/pack.py --shaders).
local N = Slopify
if not (N.painted and Shader and pcall(Shader.state, "light.wgsl")) then return end

local floor, min, max = math.floor, math.min, math.max
local LIGHT, SMOKE, WARP, LAND, LENS = "light.wgsl", "smoke.wgsl", "warp.wgsl", "land.wgsl", "lens.wgsl"
local FAILURES = 3        -- errors after which a shader gets nothing more, and the painter does its part
local runs, jobs = {}, nil        -- runs: [name] = whether it draws this frame; jobs: {name, what sends its numbers, errors}, below

-- An argument that may be a list or one number for all.
local function at(v, i) if type(v) == "table" then return v[i] end return v end

-- ---- numbers for a shader: up to 256 times four

local VALUES = 256
local formats = {}
local function send(name, list, n)
  local form = formats[n]
  if not form then
    form = "<" .. ("f"):rep(n)
    formats[n] = form
  end
  Shader.send(name, form:pack(table.unpack(list, 1, n)))
end
-- A 32-bit float holds whole numbers of 24 bits: two of 12, or a colour's three of 8.
local function two(a, b) return max(0, min(4095, floor(a))) << 12 | max(0, min(4095, floor(b))) end
local function three(r, g, b, one)
  return max(0, min(255, floor(r * one))) << 16 | max(0, min(255, floor(g * one))) << 8 | max(0, min(255, floor(b * one)))
end

-- Many things, each one value, with a table of which reach what tile of the view, so that a pixel looks only at those near it.
local ACROSS, DOWN = 6, 5
local WORDS, BITS = 8, 24
local THINGS = WORDS * BITS
local FIRST = 4 + ACROSS * DOWN * WORDS          -- the numbers before the things
assert(FIRST / 4 + THINGS <= VALUES)
local EDGE = 128          -- a place is sent as this much more than it is
local tiled = {}
local things = 0
local tileW, tileH = 1, 1
local function begin()
  things, tileW, tileH = 0, N.view.viewW / ACROSS, N.view.viewH / DOWN
  for i = 1, FIRST do tiled[i] = 0 end
end
-- One that covers x0, y0 to x1, y1 of the view, with its four numbers. A ring at cx, cy leaves out the tiles that are all nearer than `inner`.
local function add(x0, y0, x1, y1, a, b, c, d, cx, cy, inner)
  if things >= THINGS then return end
  local left, right, top, bottom = max(0, x0 // tileW), min(ACROSS - 1, x1 // tileW), max(0, y0 // tileH), min(DOWN - 1, y1 // tileH)
  if left > right or top > bottom then return end
  local word, bit = things // BITS, 1 << things % BITS
  for ty = top, bottom do
    for tx = left, right do
      local dx = inner and max(cx - tx * tileW, (tx + 1) * tileW - cx) or 0
      local dy = inner and max(cy - ty * tileH, (ty + 1) * tileH - cy) or 0
      if not inner or dx * dx + dy * dy >= inner * inner then
        local k = 5 + ((ty * ACROSS + tx) * WORDS + word) // 1 | 0
        tiled[k] = tiled[k] | bit
      end
    end
  end
  local k = FIRST + things * 4
  tiled[k + 1], tiled[k + 2], tiled[k + 3], tiled[k + 4] = a, b, c, d
  things = things + 1
end
local function sendThings(name, strength)
  tiled[1], tiled[2], tiled[3], tiled[4] = things, ACROSS, DOWN, strength
  if things > 0 then send(name, tiled, FIRST + things * 4) end
end

-- ---- what the frame asked for. Each of these keeps it, and "draw" sends it.

local plain = {}
for name, paint in pairs(Paint) do plain[name] = paint end
local function instead(name, shader, take)
  local before = plain[name]
  Paint[name] = function(...)
    if runs[shader] then return take(...) end
    if before then return before(...) end
  end
end

local lights, glow = nil, 0
instead("lights", LIGHT, function(...) lights = {...} end)
instead("glow", LIGHT, function(strength) glow = strength end)

-- A beam is one light with a length, and no row of them.
local MOST_BEAMS = 96
local BEAM = 1.7          -- how much brighter than one light of its row
local beams, beamCount = {}, 0
local row = N.lightRow
function N.lightRow(x, y, h, dx, dy, dh, pieces, radius, r, g, b, ...)
  if not runs[LIGHT] then return row(x, y, h, dx, dy, dh, pieces, radius, r, g, b, ...) end
  if beamCount >= MOST_BEAMS then return end
  beamCount = beamCount + 1
  local o = beams[beamCount] or {}
  beams[beamCount] = o
  o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9] = x, y, h + dh / 2, dx, dy, radius, r, g, b
end

local puffs, puffCount = {}, 0
instead("puffs", SMOKE, function(...)
  puffCount = puffCount + 1
  puffs[puffCount] = {...}
end)

local rings, ringCount, hazes, shakeX, shakeY, shakeTurn = {}, 0, nil, 0, 0, 0
local MOST_RINGS, MOST_HAZES = 40, 64
instead("ring", WARP, function(x, y, radius, width, strength)
  if ringCount >= MOST_RINGS then return end
  ringCount = ringCount + 1
  local o = rings[ringCount] or {}
  rings[ringCount] = o
  o[1], o[2], o[3], o[4], o[5] = x, y, radius, width, strength
end)
instead("hazes", WARP, function(...) hazes = {...} end)
-- The whole picture moves, and the camera stays: smooth, and a click is never off. It is for the next frame drawn, as the camera is.
local nextX, nextY, nextTurn = 0, 0, 0
function Paint.shake(x, y, turn)
  if runs[WARP] then
    nextX, nextY, nextTurn = x, y, turn
    x, y, turn = 0, 0, 0
  end
  plain.shake(x, y, turn)
end

local water, wind, windX, windZ = nil, 0, 1, 0
local gusts, gustCount = {}, 0
local MOST_GUSTS = 48
instead("water", LAND, function(fields) water = fields end)
instead("wind", LAND, function(strength, heading) wind, windX, windZ = strength, math.cos(heading), math.sin(heading) end)
instead("gust", LAND, function(x, y, radius, width, strength)
  if gustCount >= MOST_GUSTS then return end
  gustCount = gustCount + 1
  local o = gusts[gustCount] or {}
  gusts[gustCount] = o
  o[1], o[2], o[3], o[4], o[5] = x, y, radius, width, strength
end)

local flares, flareCount = {}, 0
local MOST_FLARES = 20
local hue, saturation, flash = 0, 1, nil
instead("flare", LENS, function(x, y, size, strength, r, g, b)
  if flareCount >= MOST_FLARES then return end
  flareCount = flareCount + 1
  local o = flares[flareCount] or {}
  flares[flareCount] = o
  o[1], o[2], o[3], o[4] = x, y, size, three(r * strength, g * strength, b * strength, 64)
end)
instead("grade", LENS, function(fields)
  hue, saturation, flash = fields.hue or hue, fields.saturation or saturation, fields.flash or flash
end)

-- Called before the effects ask: which shaders draw this frame, and nothing asked for yet.
local forget = N.forget
function N.forget()
  forget()
  for _, job in ipairs(jobs) do runs[job[1]] = job[3] < FAILURES and Shader.state(job[1]) == "on" end
  lights, glow, beamCount, puffCount, ringCount, hazes = nil, 0, 0, 0, 0, nil
  water, wind, gustCount, flareCount, hue, saturation, flash = nil, 0, 0, 0, 0, 1, nil
  shakeX, shakeY, shakeTurn, nextX, nextY, nextTurn = nextX, nextY, nextTurn, 0, 0, 0
end

-- ---- sending

local value, order = {}, {}
local LONGEST = 2000      -- pixels of a beam, one way

-- The part of a line that is near the view: from what part of it to what.
local function clip(x, y, dx, dy, w, h, reach)
  local from, to = 0, 1
  for axis = 1, 2 do
    local p, d, far = axis == 1 and x or y, axis == 1 and dx or dy, axis == 1 and w or h
    if math.abs(d) < .01 then
      if p < -reach or p > far + reach then return end
    else
      local a, b = (-reach - p) / d, (far + reach - p) / d
      if a > b then a, b = b, a end
      from, to = max(from, a), min(to, b)
    end
  end
  if from < to then return from, to end
end

local WIDER = 1.12        -- a light's circle on the screen, over its radius: a place lower than it shows farther down
local function sendLights(ui)
  begin()
  local ox, oy, w, h = ui.viewX, ui.viewY, ui.viewW, ui.viewH
  local dim = BEAM / (1 + beamCount / 40)
  for i = 1, beamCount do
    local o = beams[i]
    local x, y, dx, dy, radius = o[1] - ox, o[2] - oy, o[4], o[5], min(1023, o[6])
    local from, to = clip(x, y, dx, dy, w, h, 100)
    if from then
      x, y, dx, dy = x + dx * from, y + dy * from, dx * (to - from), dy * (to - from)
      local long = max(math.abs(dx), math.abs(dy))
      if long > LONGEST then dx, dy = dx * LONGEST / long, dy * LONGEST / long end
      local reach = radius * WIDER
      add(min(x, x + dx) - reach, min(y, y + dy) - reach, max(x, x + dx) + reach, max(y, y + dy) + reach, two(x + EDGE, y + EDGE),
        max(0, min(1023, floor(o[3]))) << 10 | floor(radius), three(o[7] * dim, o[8] * dim, o[9] * dim, 64), two(dx + 2048, dy + 2048))
    end
  end
  if lights then
    local X, Y, R, red, green, blue, H, n = table.unpack(lights)
    for i = 1, n do value[i] = min(63, max(red[i], green[i], blue[i]) * R[i] * .3) end
    local level, left = N.cut(value, n, THINGS - things)
    local still = two(2048, 2048)
    for i = 1, n do
      local v = floor(value[i])
      if v == level then left = left - 1 end
      if v > level or v == level and left >= 0 then
        local x, y, radius = X[i] - ox, Y[i] - oy, max(2, min(1023, floor(R[i])))
        local reach = radius * WIDER
        add(x - reach, y - reach, x + reach, y + reach, two(x + EDGE, y + EDGE), max(0, min(1023, floor(H[i]))) << 10 | radius,
          three(red[i], green[i], blue[i], 64), still)
      end
    end
  end
  sendThings(LIGHT, glow * .4)
end

local function sendPuffs(ui)
  begin()
  local ox, oy, w, h = ui.viewX, ui.viewY, ui.viewW, ui.viewH
  local all = 0
  for k = 1, puffCount do
    local p = puffs[k]
    local x, y, radius, alpha = p[1], p[2], p[4], p[5]
    for i = 1, p[10] do
      local px, py, r, a = at(x, i) - ox, at(y, i) - oy, at(radius, i), at(alpha, i)
      if a > .02 and px + r > 0 and px - r < w and py + r > 0 and py - r < h then
        all = all + 1
        order[all], value[all] = k << 16 | i, min(63, a * r * .8)
      end
    end
  end
  local level, left = N.cut(value, all, THINGS)
  for j = 1, all do
    local v = floor(value[j])
    if v == level then left = left - 1 end
    if v > level or v == level and left >= 0 then
      local p, i = puffs[order[j] >> 16], order[j] & 0xffff
      local x, y, r = at(p[1], i) - ox, at(p[2], i) - oy, max(2, min(1023, floor(at(p[4], i))))
      local reach = r * 1.15
      add(x - reach, y - reach, x + reach, y + reach, two(x + EDGE, y + EDGE),
        r << 14 | max(1, min(63, floor(at(p[5], i) * 63 + .5))) << 8 | floor(at(p[9], i) * 37.7) & 255,
        three(at(p[6], i), at(p[7], i), at(p[8], i), 128), at(p[3], i))
    end
  end
  sendThings(SMOKE, 0)
end

local list = {}
local function put(k, a, b, c, d)
  k = k * 4
  list[k + 1], list[k + 2], list[k + 3], list[k + 4] = a, b, c, d
end

local function sendWarp(ui)
  begin()
  local ox, oy = ui.viewX, ui.viewY
  for i = 1, ringCount do
    local o = rings[i]
    local x, y, radius, width = o[1] - ox, o[2] - oy, o[3], max(1, o[4])
    local reach, inner = radius + width, radius - width
    add(x - reach, y - reach, x + reach, y + reach, x, y, two(radius, width), o[5], x, y, inner > 0 and inner or nil)
  end
  if hazes then
    local X, Y, _, R, S, count = table.unpack(hazes)
    for i = 1, count do value[i] = min(63, at(S, i) * at(R, i) * .4) end
    local level, left = N.cut(value, count, MOST_HAZES)
    for i = 1, count do
      local v = floor(value[i])
      if v == level then left = left - 1 end
      if v > level or v == level and left >= 0 then
        local x, y, radius = at(X, i) - ox, at(Y, i) - oy, max(1, at(R, i))
        add(x - radius, y - radius, x + radius, y + radius, x, y, two(radius, 0), at(S, i))
      end
    end
  end
  if things == 0 and shakeX == 0 and shakeY == 0 and shakeTurn == 0 then return end
  tiled[1], tiled[2], tiled[3], tiled[4] = things, ACROSS, DOWN, 0
  local k = FIRST + things * 4
  tiled[k + 1], tiled[k + 2], tiled[k + 3], tiled[k + 4] = shakeX, shakeY, shakeTurn, 0
  send(WARP, tiled, k + 4)
end

local function sendLand(ui)
  if not water and wind == 0 and gustCount == 0 then return end
  put(0, water and water.caustics or 0, water and water.scale or 0, water and water.surf or 0, water and water.reach or 0)
  put(1, wind, windX, windZ, gustCount)
  for i = 1, gustCount do
    local o = gusts[i]
    put(1 + i, o[1] - ui.viewX, o[2] - ui.viewY, two(o[3], o[4]), o[5])
  end
  send(LAND, list, (2 + gustCount) * 4)
end

local function sendLens(ui)
  if flareCount == 0 and hue == 0 and saturation == 1 and not flash then return end
  put(0, hue, saturation, flareCount, 0)
  if flash then put(1, flash[1], flash[2], flash[3], flash[4]) else put(1, 0, 0, 0, 0) end
  for i = 1, flareCount do
    local o = flares[i]
    put(1 + i, o[1] - ui.viewX, o[2] - ui.viewY, max(1, o[3]), o[4])
  end
  send(LENS, list, (2 + flareCount) * 4)
end

jobs = {{LIGHT, sendLights, 0}, {SMOKE, sendPuffs, 0}, {WARP, sendWarp, 0}, {LAND, sendLand, 0}, {LENS, sendLens, 0}}
function N.sendShaders(ui)
  for _, job in ipairs(jobs) do
    if runs[job[1]] then
      local ok, e = pcall(job[2], ui)
      if not ok then
        job[3] = job[3] + 1
        Client.log(job[1] .. ": " .. tostring(e))
      end
    end
  end
end
