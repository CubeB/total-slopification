-- The shape of a unit, for one that btm no longer draws: its type's own model, read from the game's files, as shaded dots all over its faces,
-- which can be turned any way. 73_jets.lua spins what is left of an aircraft with it.
--
-- In the file a model's nose is at -z, its height is y, and its engines are at +z. The textures can't be read from here, so a face has a tone of metal by its texture's name, and the owner's colour where that is a logo.
local N = Slopify
if not (Client.file and Draw.dots) then return end

local MOST_FACES, MOST_PIECES, DEEPEST = 400, 80, 12       -- of a model; the game's own have far fewer
local MOST_DOTS = 1000     -- on one, on all its sides; about half of them show
local OPEN = .1           -- the part of its surface that is missing on one side, from which a model is open
local CLOSE = 1.75        -- pixels between two, at least
local MOST_SHOWN = 3200   -- of all models in a frame
local SHADES = 8
local EACH = 30           -- instructions for a dot, which the painter then has less of
local SUNX, SUNY, SUNZ = -.48, .78, -.4       -- the way to the sun: up and to the left, x, height and z
local EYEY, EYEZ = .8944, .4472               -- the way to the eye: what is along it shows in one pixel

local floor, min, max, sin, cos, sqrt, unpack = math.floor, math.min, math.max, math.sin, math.cos, math.sqrt, string.unpack

-- ---- colours: SHADES of each tone, the darkest first

local function ramp(r, g, b)
  local list = {}
  for k = 1, SHADES do
    local s = .22 + .95 * (k - 1) / (SHADES - 1)
    list[k] = N.nearestColour(min(1, r * s), min(1, g * s), min(1, b * s))
  end
  return list
end
local METAL = {ramp(.62, .62, .64), ramp(.5, .5, .52), ramp(.4, .4, .42), ramp(.52, .48, .4), ramp(.38, .37, .32)}
local FIRE = {N.nearestColour(1, .85, .35), N.nearestColour(1, .55, .1), N.nearestColour(.85, .25, .05)}
local TEAM = 0
local teams = {}
local function team(owner)
  local c = teams[owner]
  if not c then
    local rgb = N.teamColour(owner)
    c = ramp(rgb[1], rgb[2], rgb[3])
    teams[owner] = c
  end
  return c
end
local function tone(name)
  if not name then return 3 end
  if name:lower():find("logo", 1, true) then return TEAM end
  local sum = 0
  for i = 1, #name do sum = sum + name:byte(i) * i end
  return sum % #METAL + 1
end

-- ---- reading one

local function text(bytes, at) return (unpack("z", bytes, at + 1)) end

-- Adds the faces of the piece at `at`, of those below it and of those beside it.
local function pieces(bytes, at, ox, oy, oz, faces, depth, seen)
  while at > 0 or depth == 0 do
    seen.n = seen.n + 1
    if seen.n > MOST_PIECES or depth > DEEPEST then return end
    local _, vertices, prims, ground, x, y, z, _, _, vertexAt, primAt, beside, below = unpack("<i4i4i4i4i4i4i4i4i4i4i4i4i4", bytes, at + 1)
    x, y, z = ox + x / 65536, oy + y / 65536, oz + z / 65536
    for i = 0, prims - 1 do
      local _, corners, _, indexAt, nameAt = unpack("<i4i4i4i4i4", bytes, primAt + i * 32 + 1)
      -- the one that is `ground` is for selecting the unit, and isn't drawn
      if i ~= ground and corners >= 3 and corners <= 8 and #faces < MOST_FACES then
        local face = {tone = tone(nameAt > 0 and text(bytes, nameAt) or nil)}
        for c = 0, corners - 1 do
          local index = unpack("<I2", bytes, indexAt + c * 2 + 1)
          if index >= vertices then error("a face without a corner") end
          local vx, vy, vz = unpack("<i4i4i4", bytes, vertexAt + index * 12 + 1)
          face[c + 1] = {x + vx / 65536, y + vy / 65536, z + vz / 65536}
        end
        faces[#faces + 1] = face
      end
    end
    if below > 0 then pieces(bytes, below, x, y, z, faces, depth + 1, seen) end
    if depth == 0 then return end
    at = beside
  end
end

local function far(a, b) return sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end

-- A model: {size (of a dot), wide, open, n (its faces), and for each face the way it looks, its middle, its tone and its dots, x, y, z in turn}.
local function build(bytes)
  local faces = {}
  pieces(bytes, 0, 0, 0, 0, faces, 0, {n = 0})
  local low, high, area, sx, sy, sz = {1e9, 1e9, 1e9}, {-1e9, -1e9, -1e9}, 0, 0, 0, 0
  for _, f in ipairs(faces) do
    local nx, ny, nz = 0, 0, 0
    for i = 1, #f do
      local a, b = f[i], f[i % #f + 1]
      nx, ny, nz = nx + (a[2] - b[2]) * (a[3] + b[3]), ny + (a[3] - b[3]) * (a[1] + b[1]), nz + (a[1] - b[1]) * (a[2] + b[2])
      for k = 1, 3 do low[k], high[k] = min(low[k], a[k]), max(high[k], a[k]) end
    end
    local long = sqrt(nx * nx + ny * ny + nz * nz)
    f.area = long / 2
    area, sx, sy, sz = area + f.area, sx + nx / 2, sy + ny / 2, sz + nz / 2
    if long > 0 then f.nx, f.ny, f.nz = nx / long, ny / long, nz / long end
  end
  if area < 20 then return false end
  local step = max(CLOSE, sqrt(area / MOST_DOTS))
  -- it turns around its middle
  local mx, my, mz = (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2
  local m = {size = step <= 2 and 2 or 3, wide = max(high[1] - low[1], high[3] - low[3]), n = 0,
    -- the faces of a closed one look every way alike. One without a belly shows what is inside it when it is turned over.
    open = sqrt(sx * sx + sy * sy + sz * sz) > OPEN * area}
  for _, f in ipairs(faces) do
    if f.nx then
      local dots, cx, cy, cz = {}, 0, 0, 0
      -- one of three corners is one of four with two at one place, and what is beyond a fourth is a face of its own
      for k = 2, max(2, #f - 1), 2 do
        local a, b, c, d = f[1], f[k], f[k + 1] or f[k], f[k + 2] or f[k + 1] or f[k]
        local across, down = max(1, floor(max(far(a, b), far(d, c)) / step + .6)), max(1, floor(max(far(b, c), far(a, d)) / step + .6))
        for i = 0, across - 1 do
          local u = (i + .5) / across
          for j = 0, down - 1 do
            local v = (j + .5) / down
            local pa, pb, pc, pd = (1 - u) * (1 - v), u * (1 - v), u * v, (1 - u) * v
            local n = #dots
            dots[n + 1] = a[1] * pa + b[1] * pb + c[1] * pc + d[1] * pd - mx
            dots[n + 2] = a[2] * pa + b[2] * pb + c[2] * pc + d[2] * pd - my
            dots[n + 3] = a[3] * pa + b[3] * pb + c[3] * pc + d[3] * pd - mz
          end
        end
      end
      for i = 1, #f do cx, cy, cz = cx + f[i][1] / #f, cy + f[i][2] / #f, cz + f[i][3] / #f end
      m.n = m.n + 1
      m[m.n] = {f.nx, f.ny, f.nz, cx - mx, cy - my, cz - mz, f.tone, dots}
    end
  end
  return m
end

-- How far the pieces of a model reach from its middle, and how high, turned any way about their own joints: a solar collector opens far
-- beyond its size, which is of its model as the file has it. The first piece stands still.
local function spread(bytes)
  local wide, top, count = 0, 0, 0
  local function piece(at, ox, oy, oz, depth)
    count = count + 1
    if count > MOST_PIECES or depth > DEEPEST then return 0 end
    local _, vertices, _, _, x, y, z, _, _, vertexAt, _, _, below = unpack("<i4i4i4i4i4i4i4i4i4i4i4i4i4", bytes, at + 1)
    x, y, z = ox + x / 65536, oy + y / 65536, oz + z / 65536
    local own = 0
    for i = 0, depth > 0 and vertices - 1 or -1 do
      local vx, vy, vz = unpack("<i4i4i4", bytes, vertexAt + i * 12 + 1)
      own = max(own, vx * vx + vy * vy + vz * vz)
    end
    own = sqrt(own) / 65536
    while below > 0 and count <= MOST_PIECES do
      local dx, dy, dz, _, _, _, _, beside = unpack("<i4i4i4i4i4i4i4i4", bytes, below + 17)
      own = max(own, sqrt(dx * dx + dy * dy + dz * dz) / 65536 + piece(below, x, y, z, depth + 1))
      below = beside
    end
    if depth > 0 then wide, top = max(wide, sqrt(x * x + z * z) + own), max(top, y + own) end
    return own
  end
  piece(0, 0, 0, 0, 0)
  return {wide, top}
end

local models, wanted = {}, {}             -- [type] = the model, or false when there is none; and those to be read soon
local reaches, asked = {}, {}             -- the same of how far they reach
local function fileOf(type)
  local name = UnitDefs[type].unitname:lower()
  local unit = Client.file("units/" .. name .. ".fbi")
  name = unit and unit:lower():match("[%s;{]objectname%s*=%s*([%w_%-]+)") or name
  return Client.file("objects3d/" .. name .. ".3do") or ""
end
-- The model of a unit type, or false.
function N.model(type)
  local m = models[type]
  if m == nil then
    local ok, made = pcall(build, fileOf(type))
    m = ok and made or false
    models[type] = m
  end
  return m
end
-- Reads it in one of the next frames, one a frame, so that it is there when it is needed. It takes about 130,000 instructions, and
-- "drawscreen" has the most to spare.
function N.modelSoon(type)
  if models[type] == nil then wanted[type] = true end
end
-- How far and how high the pieces of a unit type reach, as {far, high}: false where its model can't be read, and nil until it was, soon.
function N.reach(type)
  if reaches[type] == nil then asked[type] = true end
  return reaches[type]
end
N.on("drawscreen", "models", function()
  local type = next(asked)
  if type then
    asked[type] = nil
    local ok, far = pcall(spread, fileOf(type))
    reaches[type] = ok and far
    return
  end
  type = next(wanted)
  if not type then return end
  wanted[type] = nil
  N.model(type)
end)

-- ---- drawing them, in the layer that is being drawn

local XS, YS, CS, counts = {[2] = {}, [3] = {}}, {[2] = {}, [3] = {}}, {[2] = {}, [3] = {}}, {[2] = 0, [3] = 0}
local order, depth, look = {}, {}, {}
local function nearer(a, b) return depth[a] < depth[b] end

-- Puts a model's middle at x, y on the screen. `yaw` is the way of its nose on the map (0 to the right, a quarter turn down the screen), then
-- `pitch` turns the nose down and `roll` turns it around its length, all in radians. `burnt` from 0 to 1 darkens it, and `fire` is a number
-- that changes which faces burn, or nil for none. Says whether there was room for it.
function N.drawModel(m, x, y, yaw, pitch, roll, owner, burnt, fire)
  local size = m.size
  local shown = counts[2] + counts[3]
  if shown >= MOST_SHOWN then return false end
  local cy, sy, cp, sp, cr, sr = cos(yaw), sin(yaw), cos(pitch), sin(pitch), cos(roll), sin(roll)
  -- where the file's z (the tail), its x and what is up go to: x, height and z on the map
  local fx, fy, fz = -cy * cp, sp, -sy * cp
  local ux, uy, uz = cy * sp, cp, sy * sp
  local rx, ry, rz = -sy, 0, cy
  rx, ry, rz, ux, uy, uz = rx * cr + ux * sr, uy * sr, rz * cr + uz * sr, ux * cr - rx * sr, uy * cr, uz * cr - rz * sr
  local n = 0
  for i = 1, m.n do
    local f = m[i]
    local a, b, c = f[1], f[2], f[3]
    local ny, nz = a * ry + b * uy + c * fy, a * rz + b * uz + c * fz
    local near = ny * EYEY + nz * EYEZ > 0
    if near or m.open then
      n = n + 1
      order[n] = i
      look[i] = near and (a * rx + b * ux + c * fx) * SUNX + ny * SUNY + nz * SUNZ or 0
      a, b, c = f[4], f[5], f[6]
      depth[i] = (a * ry + b * uy + c * fy) * EYEY + (a * rz + b * uz + c * fz) * EYEZ
    end
  end
  for i = #order, n + 1, -1 do order[i] = nil end
  table.sort(order, nearer)
  -- on the screen: a point's height moves it up by half
  local xx, xy, xz, yx, yy, yz = rx, ux, fx, rz - ry / 2, uz - uy / 2, fz - fy / 2
  local xs, ys, cs, count = XS[size], YS[size], CS[size], counts[size]
  local bright, mark, half = 1 - .38 * burnt, team(owner), size / 2
  x, y = x - half, y - half
  for k = 1, n do
    local i = order[k]
    local f = m[i]
    local shade = floor((.3 + .7 * max(0, look[i])) * bright * SHADES) + 1
    local colour = (f[7] == TEAM and mark or METAL[f[7]])[min(SHADES, shade)]
    -- a face that burns has flames for a part of its dots
    local flame, other = fire and (i * 3 + fire) % 8 == 0 and FIRE[(i + fire) % 3 + 1], colour
    local dots = f[8]
    for d = 1, #dots, 3 do
      local a, b, c = dots[d], dots[d + 1], dots[d + 2]
      if flame then colour = (d * 5 + fire) % 7 < 3 and flame or other end
      count = count + 1
      xs[count], ys[count], cs[count] = (x + a * xx + b * xy + c * xz) // 1 | 0, (y + a * yx + b * yy + c * yz) // 1 | 0, colour
    end
  end
  counts[size] = count
  return true
end

-- Hands them to btm, after the last one of a frame.
function N.sendModels()
  local all = 0
  for size = 2, 3 do
    local n = counts[size]
    if n > 0 then
      local xs, ys, cs = XS[size], YS[size], CS[size]
      for i = #xs, n + 1, -1 do xs[i], ys[i], cs[i] = nil, nil, nil end
      Draw.dots(xs, ys, cs, size)
      all, counts[size] = all + n, 0
    end
  end
  N.spent = all * EACH
end
