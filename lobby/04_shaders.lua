-- The effects by the mod's own shaders, where btm runs them (shaders/steps.json says which there are and in which order). What the other scripts
-- ask of Paint is kept as lists, and sent when the frame's asking is over. They are all or none: while a step doesn't run, as the player
-- hasn't allowed shaders or btm has switched them off, the painter's dots do all of it (03_paint.lua). The interface is btm's
-- specs/client-lua.md, section 4.16.
--
-- A mod has shaders only when it is packed with them (tools/pack.py --shaders).
local N = Slopify
if not (N.painted and Shader and Shader.version and Shader.version() >= 3 and pcall(Shader.state, "last.wgsl")) then return end

local floor, ceil, min, max, sqrt, abs = math.floor, math.ceil, math.min, math.max, math.sqrt, math.abs
local pack, unpack, concat = string.pack, table.unpack, table.concat

local STEPS = {"tile", "relief", "shore", "shore2", "shore3", "open", "beach", "sea", "counts", "beach2", "sea2", "counts2", "floor", "shape", "fallen", "tags", "dents", "cast", "plates", "reach", "plate_reach", "web",
  "surf", "wakes", "waves", "caustics", "around", "water", "stains", "gusts", "breeze", "marks", "land", "holo", "rings", "many", "heat", "haze", "shards", "shard_shapes", "cases",
  "case_shapes", "shade", "trails", "puffs", "lit", "lights", "bright", "trail_glow", "holo_glow", "shard_glow", "down2", "down3", "down4", "down5",
  "down6", "up5", "up4", "up3", "up2", "up1", "flares", "last"}
local FAILURES = 3        -- errors in sending after which the painter does it all
-- How much work the steps do, the most first: how much longer the steps to a light are, whether the water has all of its detail, how
-- many lights cast shadows, how many times the lights may cover the view, how many of its pixels there are to one of the waves each way, and
-- how many numbers of light and shade there are to one of its pixels each way, as far as the screen has that many, and up to how many pixels
-- of the view: past that it is one; and the side of the caustics' tile. Those pictures have one size in every view, so in a very
-- large one a step is coarser than asked for here (shaders/lib/base.wgsl, `fit`).
local QUALITY = {{1, 1, 4, 8, 1, 2, math.huge, 768}, {1.5, 1, 2, 5, 2, 2, math.huge, 512}, {2.2, 0, 1, 3, 2, 1, 0, 384}, {3, 0, 0, 1.5, 3, 1, 0, 256}}
local FEW = {rings = 40, wakes = 1500, puffs = 420, marks = 3000, shards = 1400, cases = 400, trails = 500, builds = 60}      -- 03_paint.lua's
local ALL = {rings = 64, wakes = 4096, puffs = 2048, marks = 8192, shards = 4096, cases = 1024, trails = 2048, builds = 128}

local runs, failures = false, 0

-- ---- how much work they get. btm counts how long a mod's shaders took more than a frame may take (Shader.limit: 10 ms, or 20 on a dedicated
-- adapter since version 1.8 of the interface), less how long they didn't, and at 3 s it switches them off (Shader.time).
--
-- Where btm says it, the levels of QUALITY go as in the old FX version: from the finest, down when the mean of `SOME` measures or more is over
-- the limit, and up when that of `MANY` is under a third of it, of twice as many after each step down. The mean starts anew at each level,
-- without the first `LATE` measures, which may still be of the level before: btm tells a frame's time two to four frames later.
--
-- The rest is the safety net under that, and all there is on a btm that doesn't say it. It counts as btm does, a little sooner and with room
-- to spare: at each step of `STEP_DOWN` they get less to do. A level is no matter of the time alone, as an adapter with little to do lowers
-- its clock until a frame takes long again.
--
-- After the levels of QUALITY come those of need: at each the dearest thing left goes, and at last the painter's dots do it all, as with the
-- shaders off the player would have none until the next match. More is tried after some calm, and later each time that it was too much, so
-- that the look doesn't go to and fro.
local ALLOWED, PART = 10, .98                 -- milliseconds, where btm doesn't say; and how much of the time is taken
local FIRST = Shader.limit and 1 or 2         -- the level to begin with, until it is known what the adapter can do
local SOME, MANY, LATE, ROOM = 8, 150, 3, 1 / 3        -- measures, and the part of the limit
-- Of the count, in milliseconds; what it must have grown at a level that is too much; the time between two steps down.
local STEP_DOWN, GROWN, AGAIN, LAST_RESORT, NOW = 1000, 200, 300, 2500, 2750
local CALM, MOST_CALM = 10000, 320000         -- milliseconds
local NO_GLOW, NO_WAVES, NO_SUN, NO_LIGHTS, NO_MARKS, PAINTER = 5, 6, 7, 8, 9, 10
local level, mean, over, calm, last = FIRST, 0, 0, CALM, nil
local least = 0                               -- of the count at this level: it sinks slowly, also where the level is right
local measuredAt, changedAt, triedAt, dotsUntil = nil, 0, nil, nil
local seen, failed = 0, 0                     -- how many measures there were at this level, and how many steps down there ever were
local function pace()
  local ms, now = Shader.time and Shader.time(), Client.time()
  if not ms or ms == last or ms == 0 then return end               -- one frame's time is told in several
  last = ms
  seen = seen + 1
  if seen > 0 then mean = seen == 1 and ms or mean * .8 + ms * .2 end
  local since = min(250, now - (measuredAt or now))
  measuredAt = now
  local told = Shader.limit and Shader.limit()
  local limit = (told or ALLOWED) * PART
  over = max(0, over + (ms > limit and since or -since))
  least = min(least, over)
  local more
  if told and level <= #QUALITY then more = seen >= MANY << min(failed, 6) and mean < limit * ROOM
  else more = over == 0 and now - changedAt >= calm end
  if told and level < #QUALITY and seen >= SOME and mean > limit
    or over >= STEP_DOWN and level < PAINTER and (over - least >= GROWN and now - changedAt >= AGAIN or over >= NOW) then
    -- what was tried lately was too much
    if triedAt and now - triedAt < 2 * CALM then calm = min(MOST_CALM, calm * 2) end
    level, changedAt, triedAt, least, seen, failed = level + 1, now, nil, over, -LATE, failed + 1
    if over >= LAST_RESORT then level = PAINTER end
    if level == PAINTER then dotsUntil = now + max(calm, 60000) end
  elseif more and level > 1 then
    level, changedAt, triedAt, seen = level - 1, now, now, -LATE
  end
end
-- Whether the shaders have a rest, as even the least of them was too much.
local function resting()
  if level < PAINTER then return false end
  if Client.time() < dotsUntil then return true end
  level, changedAt, triedAt, measuredAt, least, seen = PAINTER - 1, Client.time(), Client.time(), nil, over, -LATE
  return false
end
function N.level_of_shaders() return level, mean, over end

-- An argument that may be a list or one number for all.
local function at(v, i) if type(v) == "table" then return v[i] end return v end

-- ---- numbers for a shader

local forms = {}
local function form(n)
  local f = forms[n]
  if not f then
    f = "<" .. ("f"):rep(n)
    forms[n] = f
  end
  return f
end
local AT_ONCE = 256
-- The first n numbers of a list, or one number n times, up to a whole number of values of four.
local function column(v, n)
  local full = (n + 3) // 4 * 4
  if type(v) ~= "table" then return pack("<f", v):rep(full) end
  local parts = {}
  for first = 1, n, AT_ONCE do
    local last = min(n, first + AT_ONCE - 1)
    parts[#parts + 1] = pack(form(last - first + 1), unpack(v, first, last))
  end
  if full > n then parts[#parts + 1] = ("\0"):rep((full - n) * 4) end
  return concat(parts)
end
local ONE = ("\0"):rep(16)
local function send(step, bytes, shapes) Shader.send(step .. ".wgsl", bytes or ONE, shapes or 1) end

-- ---- what the frame asked for: for each kind its calls, each the columns with `n`, how many there are, and `number`, which the step takes with it

local KINDS = {"lights", "wakes", "puffs", "trails", "marks", "craters", "stains", "shards", "cases", "hazes"}
local asked, count = {}, {}
for _, kind in ipairs(KINDS) do asked[kind], count[kind] = {}, 0 end
local function ask(kind, n, number, ...)
  if n <= 0 then return end
  local calls = asked[kind]
  calls[#calls + 1] = {n = n, number = number, ...}
  count[kind] = count[kind] + n
end

local plain = {}
for name, paint in pairs(Paint) do plain[name] = paint end
local function instead(name, take)
  local before = plain[name]
  Paint[name] = function(...)
    if runs then return take(...) end
    if before then return before(...) end
  end
end

instead("lights", function(x, y, radius, r, g, b, h, n) ask("lights", n, 0, x, y, h, radius, r, g, b) end)
instead("wakes", function(ax, ay, bx, by, wa, wb, ha, hb, fa, fb, n) ask("wakes", n, 0, ax, ay, bx, by, wa, wb, ha, hb, fa, fb) end)
instead("puffs", function(x, y, h, radius, alpha, r, g, b, seed, n) ask("puffs", n, 0, x, y, h, radius, alpha, r, g, b, seed) end)
instead("trails", function(ax, ay, bx, by, wa, wb, ha, hb, aa, ab, r, g, b, n) ask("trails", n, 0, ax, ay, bx, by, wa, wb, ha, hb, aa, ab, r, g, b) end)
instead("shards", function(x, y, h, size, a1, a2, a3, r, g, b, heat, n) ask("shards", n, 0, x, y, h, size, a1, a2, a3, r, g, b, heat) end)
instead("cases", function(x, y, h, long, angle, r, g, b, thick, alpha, n) ask("cases", n, 0, x, y, h, long, angle, r, g, b, thick, alpha) end)
-- The glass of a hologram is a look of the unit (05_looks.lua): without it btm shows its own way of building.
local builds = {}
instead("build", function(unit, strength, r, g, b)
  if strength > 0 and N.looks and N.looks() then builds[#builds + 1] = {unit, strength, r, g, b} end
end)
instead("hazes", function(x, y, h, radius, strength, n) ask("hazes", n, 0, x, y, h, radius, strength) end)
local PRESSED, STAINS = {tread = 0, wheel = 1, foot = 2}, {scorch = 0, oil = 1}
local function marks(kind, ax, ay, bx, by, half, phase, alpha, n)
  if STAINS[kind] then return ask("stains", n, STAINS[kind], ax, ay, half, alpha) end
  if kind ~= "crater" then return ask("marks", n, PRESSED[kind], ax, ay, bx, by, half, phase, alpha) end
  ask("marks", n, 3, ax, ay, ax, ay, half, 0, alpha)
  ask("craters", n, 0, ax, ay, half, alpha)
end
instead("marks", marks)
instead("mark", function(kind, ax, ay, bx, by, half, phase, alpha) marks(kind, ax, ay, bx, by, half, phase, alpha, 1) end)

-- Rings, gusts and flares come one by one: the numbers of each are two values.
local rings, gusts, flares = {}, {}, {}
local function pair(list, a, b, c, d, e, f, g, h)
  local n = #list
  list[n + 1], list[n + 2], list[n + 3], list[n + 4], list[n + 5], list[n + 6], list[n + 7], list[n + 8] = a, b, c, d, e, f, g, h
end
instead("ring", function(x, y, radius, width, strength) pair(rings, x - N.view.viewX, y - N.view.viewY, radius, width, strength, 0, 0, 0) end)
instead("gust", function(x, y, radius, width, strength)
  if strength > 0 then pair(gusts, x - N.view.viewX, y - N.view.viewY, radius, width, strength, 0, 0, 0) end
end)
instead("flare", function(x, y, size, strength, r, g, b) pair(flares, x - N.view.viewX, y - N.view.viewY, size, strength, r, g, b, 0) end)

local shadows, crisp, glow, water, wind, grade, shake
Paint.shadows = function(strength, softness, lights) if runs then shadows = {strength, max(.3, min(24, softness)), lights and 1 or 0} end end
Paint.crisp = function(on) crisp = on end
instead("glow", function(strength, radius) glow = {strength, radius} end)
instead("water", function(fields) water = fields end)
instead("wind", function(strength, heading) wind = {strength, heading} end)
-- The calls of a frame come one on the other: what one flash hides of the picture, it hides of the flash under it too.
instead("grade", function(fields)
  local g = grade or {0, 1, 1, 0, 0, 0, 0}
  local f, under = fields.flash or {0, 0, 0, 0}, g[7]
  local alpha = f[4] + under * (1 - f[4])
  grade = {g[1] + (fields.hue or 0), min(4, g[2] * (fields.saturation or 1)), min(4, g[3] * (fields.contrast or 1)), 0, 0, 0, alpha}
  for i = 1, alpha > 0 and 3 or 0 do grade[3 + i] = (f[i] * f[4] + g[3 + i] * under * (1 - f[4])) / alpha end
end)
-- The whole picture moves, and the camera stays: a click is never off.
local FARTHEST, STEEPEST = 96, .2
instead("shake", function(x, y, turn)
  local s = shake or {0, 0, 0}
  shake = {max(-FARTHEST, min(FARTHEST, s[1] + x)), max(-FARTHEST, min(FARTHEST, s[2] + y)), max(-STEEPEST, min(STEEPEST, s[3] + turn))}
end)

function N.shaded() return runs end

-- Called before the effects ask: whether the steps draw this frame, and nothing asked for yet.
local forget = N.forget
function N.forget()
  forget()
  local on = failures < FAILURES and not resting()
  for i = 1, on and #STEPS or 0 do
    if Shader.state(STEPS[i] .. ".wgsl") ~= "on" then
      on = false
      break
    end
  end
  if on ~= runs then N.most(on and ALL or FEW) end
  runs = on
  if on then pace() end
  for _, kind in ipairs(KINDS) do
    if count[kind] > 0 then asked[kind], count[kind] = {}, 0 end
  end
  if #rings > 0 then rings = {} end
  if #gusts > 0 then gusts = {} end
  if #flares > 0 then flares = {} end
  if #builds > 0 then builds = {} end
  shadows, crisp, glow, water, wind, grade, shake = nil, false, nil, nil, nil, nil, nil
end

-- ---- lists: the view's corner, how many calls, and `last`; each call's first shape, how many, where its columns start and its number; the columns

-- Without `last` it is where the numbers after the lists will be.
local function listed(kind, columns, last)
  local calls, head, body = asked[kind], {}, {}
  local first, start = 0, 1 + #calls
  for i = 1, #calls do
    local c = calls[i]
    head[i + 1] = pack("<ffff", first, c.n, start, c.number)
    for k = 1, columns do body[#body + 1] = column(c[k], c.n) end
    first, start = first + c.n, start + columns * ((c.n + 3) // 4)
  end
  head[1] = pack("<ffff", N.view.viewX, N.view.viewY, #calls, last or start)
  return concat(head) .. concat(body)
end

-- The things of a kind from the lowest up, the number of each: their heights are the third column. A few hundred heights are told apart.
local HEIGHTS = 1023
local heights, order, tally = {}, {}, {}
local function lowestFirst(kind)
  local n, low, high = 0, math.huge, -math.huge
  for _, c in ipairs(asked[kind]) do
    local h = c[3]
    for i = 1, c.n do
      local v = at(h, i)
      n = n + 1
      heights[n] = v
      if v < low then low = v end
      if v > high then high = v end
    end
  end
  local part = high > low and HEIGHTS / (high - low) or 0
  for i = 0, HEIGHTS do tally[i] = 0 end
  for i = 1, n do
    local k = (heights[i] - low) * part // 1 | 0
    heights[i], tally[k] = k, tally[k] + 1
  end
  local sum = 0
  for i = 0, HEIGHTS do tally[i], sum = sum, sum + tally[i] end
  for i = 1, n do
    local k = heights[i]
    local place = tally[k] + 1
    tally[k], order[place] = place, i - 1
  end
  return column(order, n)
end

-- ---- how many there are, those much weaker than others counting less: 0 with up to `few` of them, 1 from `many` on

local function crowded(sum, squares, few, many)
  local x = squares > 0 and max(0, min(1, (sum * sum / squares - few) / (many - few))) or 0
  return x * x * (3 - 2 * x)
end

-- ---- lights

-- The frame's lights that shine, the strongest first: their columns, the order, how many, and how crowded they are.
local BUCKETS = 255
local strong, sorted = {}, {}
local function strongest()
  local c = asked.lights[1]
  if not c then return nil, 0, 0 end
  local R, red, green, blue = c[4], c[5], c[6], c[7]
  local most, sum, squares = 0, 0, 0
  for i = 1, c.n do
    local s = max(red[i], green[i], blue[i]) * R[i]
    strong[i], sum, squares = s, sum + s, squares + s * s
    if s > most then most = s end
  end
  for i = 0, BUCKETS do tally[i] = 0 end
  local part = most > 0 and BUCKETS / most or 0
  for i = 1, c.n do
    local k = BUCKETS - (strong[i] * part // 1 | 0)
    tally[k] = tally[k] + 1
  end
  local before = 0
  for i = 0, BUCKETS do tally[i], before = before, before + tally[i] end
  for i = 1, c.n do
    local k = BUCKETS - (strong[i] * part // 1 | 0)
    tally[k] = tally[k] + 1
    sorted[tally[k]] = i
  end
  -- those of one bucket among themselves
  local n = c.n
  for i = 2, n do
    local own, k = sorted[i], i
    local s = strong[own]
    while k > 1 and strong[sorted[k - 1]] < s do
      sorted[k] = sorted[k - 1]
      k = k - 1
    end
    sorted[k] = own
  end
  while n > 0 and strong[sorted[n]] <= 0 do n = n - 1 end
  return c, n, crowded(sum, squares, 10, 40)
end

-- The numbers of the first `most` of them, two values each, for what takes light from them in its corners.
local function lampsOf(c, n, most)
  local list, k, ox, oy = {}, 0, N.view.viewX, N.view.viewY
  for i = 1, min(n, most) do
    local l = sorted[i]
    list[k + 1], list[k + 2], list[k + 3], list[k + 4] = c[1][l] - ox, c[2][l] - oy, c[3][l], c[4][l]
    list[k + 5], list[k + 6], list[k + 7], list[k + 8] = c[5][l], c[6][l], c[7][l], 0
    k = k + 8
  end
  return column(list, k), min(n, most)
end

-- Those that are drawn, two values each: the strongest, as long as they cover the view no more than so often. The first few cast shadows.
local function shown(c, n, casts, quality)
  local list, lit, k, m, ox, oy = {}, {}, 0, 0, N.view.viewX, N.view.viewY
  local area = N.view.viewW * N.view.viewH
  local left = area * quality[4]
  for i = 1, n do
    local l = sorted[i]
    local radius = c[4][l]
    local own = min(radius * radius * 4, area)
    if own <= left then
      left = left - own
      local x, y, h, r, g, b, number = c[1][l] - ox, c[2][l] - oy, c[3][l], c[5][l], c[6][l], c[7][l], casts and i <= quality[3] and i or 0
      list[k + 1], list[k + 2], list[k + 3], list[k + 4], list[k + 5], list[k + 6], list[k + 7], list[k + 8] = x, y, h, radius, r, g, b, number
      k = k + 8
      if number > 0 then
        lit[m + 1], lit[m + 2], lit[m + 3], lit[m + 4], lit[m + 5], lit[m + 6], lit[m + 7], lit[m + 8] = x, y, h, radius, r, g, b, number
        m = m + 8
      end
    end
  end
  return column(list, k), k // 8, column(lit, m), m // 8
end

-- ---- what casts shadows: the models in the view, two values each, and the highest of them

local MOST_THINGS = 700
local FEATURES_EVERY = 10       -- ticks between two looks at what lies on the map
local SHOT = {[1] = 10, [3] = 10, [6] = 8}      -- by its kind half the size of one that is a model
local lying, lyingX, lyingZ, lookedAt = {}, {}, {}, nil

-- The features that are models, as {x, z, y, half, high}, and their cells.
local function lookAtFeatures()
  if lookedAt and N.tick >= lookedAt and N.tick < lookedAt + FEATURES_EVERY then return end
  lookedAt = N.tick
  lying, lyingX, lyingZ = {}, {}, {}
  local v = View.features({"type", "cx", "cz", "x", "y", "z", "seen"})
  local cxs, czs = v.cx, v.cz
  local type, xs, ys, zs, seen = v.type, v.x, v.y, v.z, v.seen
  local models = N.modelFeatures
  if not models then
    models = {}
    N.modelFeatures = models
  end
  for i = 1, v.n do
    local t = type[i]
    local m = models[t]
    if m == nil then
      local d = FeatureDefs[t]
      m = d and d.model and {max(d.footprintX, d.footprintZ) * 8 + 12, max(d.height, 24) + 16} or false
      models[t] = m
    end
    if m and seen[i] then
      local k = #lying + 1
      lying[k], lyingX[k], lyingZ[k] = {xs[i], zs[i], ys[i], m[1], m[2]}, cxs[i], czs[i]
    end
  end
end

-- The trees that fall or lie, three values each, which add themselves to what casts shadows: {x, z, foot, half, high}.
local WIDE, TALL = .45, 1            -- of a tree's height half the width of its picture, and the rows of it over the foot: so are most of the game's
local LYING, THICK = 1.3, .5         -- how long one that lies is drawn, of its height, and the least of that
local feet = {}                      -- [cell] = {x, z, y, half its picture's width, its rows}, or false where there is none

-- Half the width of a tree's picture and its rows, from the game's files: many a tree of 70 rows is 40 high by FeatureDefs.
local PLANTS = {"green/trees", "archi/trees", "archi/trees2", "lush/trees"}
local plants, sizes = nil, {}
local function sizeOf(d)
  local name = (d.name or ""):lower()
  local size = sizes[name]
  if size then return size[1], size[2] end
  if not plants then
    plants = {}
    for _, f in ipairs(PLANTS) do
      local text = Client.file and Client.file("features/" .. f .. ".tdf") or ""
      for of, body in text:gmatch("%[([^%]]+)%]%s*{([^{}]*)}") do plants[of:lower()] = body end
    end
  end
  local high = max(12, min(96, d.height or 0))
  size = {high * WIDE, high * TALL}
  local body = plants[name]
  local function value(key)
    local _, to = body:lower():find(key .. "%s*=%s*")
    return to and body:match("^[^;%s]+", to + 1)
  end
  local file, entry = body and value("filename"), body and value("seqname")
  local picture = file and entry and Image and Image.gaf and Image.gaf("anims/" .. file .. ".gaf", entry, 0)
  if picture then
    local w, h = Image.size(picture)
    Image.free(picture)
    size = {max(4, min(96, w / 2)), max(12, min(192, h))}
  end
  sizes[name] = size
  return size[1], size[2]
end

local function fallenTrees(things)
  local t = N.toppled
  if not t then return "", 0 end
  local missing = false
  for i = 1, t.n do
    local cell = t.cx[i] << 16 | t.cz[i]
    if feet[cell] == nil then feet[cell], missing = false, true end
  end
  if missing then
    local v = View.features({"type", "cx", "cz", "x", "y", "z"})
    local type, cxs, czs = v.type, v.cx, v.cz
    for i = 1, v.n do
      local cell = cxs[i] << 16 | czs[i]
      if feet[cell] == false then
        local d = FeatureDefs[type[i]]
        if d and not d.model then feet[cell] = {v.x[i], v.z[i], v.y[i], sizeOf(d)} end
      end
    end
  end
  local list, k, view = {}, 0, N.view
  for i = 1, t.n do
    local f = feet[t.cx[i] << 16 | t.cz[i]]
    local angle = max(0, min(math.pi / 2, t.angle[i]))
    if f and (angle > 0 or t.burnt[i] > 0) then
      local s, c, ex, ey = math.sin(angle), math.cos(angle), math.cos(t.heading[i]), math.sin(t.heading[i])
      -- one that falls straight at the viewer goes by one side
      if abs(ex) < .12 then ex = ex < 0 and -.12 or .12 end
      local x, y = LYING * s * ex, LYING * s * ey - c
      local long = max(1e-6, sqrt(x * x + y * y))
      local half, rows, px, pz = f[4], f[5], f[1] - view.scrollX, f[2] - view.scrollZ
      local reach = max(long, THICK) * rows + half
      if px + reach > 0 and px - reach < view.viewW and pz - f[3] / 2 + reach > 0 and pz - f[3] / 2 - reach < view.viewH then
        list[k + 1], list[k + 2], list[k + 3], list[k + 4] = px, pz - f[3] / 2, f[3], half
        list[k + 5], list[k + 6], list[k + 7], list[k + 8] = x / long, y / long, max(long, THICK), rows
        list[k + 9], list[k + 10], list[k + 11], list[k + 12] = s, c, 0, 0
        k = k + 12
        things[#things + 1] = {f[1], f[2], f[3], reach, 2 * c * rows + .6 * half * s}
      end
    end
  end
  return column(list, k), k // 12
end

-- Their list and number, and the highest of those that stand, the highest and the lowest of those that fly or dive (no
-- shadow is looked for past these).
local NONE_FLY = 1e6
local OPENS, HIGHER = 2, 1.5         -- how many times its size a building is taken to reach at most, and its height
local function things(trees)
  local list, k, standing, flying, low = {}, 0, 0, 0, NONE_FLY
  local view, lifted = N.view, N.lifted or {}
  local sx, sz, w, h, sea, ground = view.scrollX, view.scrollZ, view.viewW, view.viewH, N.sea, Map.height
  local function add(x, z, foot, half, high, id, leans)
    local px, py = x - sx, z - sz
    local row = py - foot / 2
    if k >= MOST_THINGS * 8 or px + half < 0 or px - half > w or row + half < 0 or row - high / 2 - half > h then return end
    local over = foot - max(sea, ground(x, z) or 0)
    list[k + 1], list[k + 2], list[k + 3], list[k + 4] = px, py, foot, high
    list[k + 5], list[k + 6], list[k + 7], list[k + 8] = half, leans and 2 or (over > 14 or foot + high < sea) and 1 or 0, id, over + high
    k = k + 8
    local how, top = list[k - 2], foot + high + 4
    if how ~= 1 and top > standing then standing = top end
    if how == 1 or foot - 4 < sea then
      flying, low = max(flying, top), min(low, foot - 4)
    elseif how == 2 then
      flying, low = max(flying, top), min(low, foot + 14)
    end
  end
  local v = N.units()
  for i = 1, v.n do
    local d = UnitDefs[v.type[i]]
    if d then
      local half, high = sqrt(d.modelWidth ^ 2 + d.modelLength ^ 2) / 2, d.modelHeight
      -- what a building opens or turns may reach past its size. Others are looked for in no more than that, as it takes time.
      local reach = not d.mobile and N.reach and N.reach(v.type[i])
      if reach then half, high = max(half, min(reach[1], half * OPENS + 8)), max(high, min(reach[2], high * HIGHER)) end
      add(v.x[i], v.z[i], v.y[i] + (lifted[v.id[i]] or 0), half, high + 4, v.id[i])
    end
  end
  lookAtFeatures()
  for i = 1, #lying do
    local f = lying[i]
    add(f[1], f[2], f[3], f[4], f[5], 0)
  end
  for _, f in ipairs(trees) do add(f[1], f[2], f[3], f[4], f[5], 0, true) end
  local shots, n = N.shots()
  for i = 1, n do
    local s = shots[i]
    local half = SHOT[s.kind]
    if half then add(s.x, s.z, s.h - half, half, half * 2, 0) end
  end
  return list, k // 8, standing, flying, low
end

-- Pieces of a unit that broke up fly about for some time, and btm tells of none: the part of the view where some may be, as {x, y, how far the
-- places are apart at which the step looks for one, how many a row has}, how many places, and the highest and the lowest of them.
local PIECES_FLY, PIECE_SPEED, PIECE_HIGH = 120, 5, 200     -- ticks, pixels a tick, pixels
local MOST_PLACES = 60000
local broken, brokenTick = {}, nil
local function pieces()
  local tick, view = N.tick, N.view
  if tick ~= brokenTick then
    if brokenTick and tick < brokenTick then broken = {} end
    brokenTick = tick
    for _, d in ipairs(N.deaths()) do broken[#broken + 1] = {d.x, d.z, d.y, tick} end
  end
  local x0, y0, x1, y1, high, low = view.viewW, view.viewH, 0, 0, 0, NONE_FLY
  for i = #broken, 1, -1 do
    local d = broken[i]
    local age = tick - d[4]
    if age > PIECES_FLY then
      broken[i] = broken[#broken]
      broken[#broken] = nil
    else
      local far, x, y = 40 + PIECE_SPEED * age, d[1] - view.scrollX, d[2] - d[3] / 2 - view.scrollZ
      x0, x1 = min(x0, x - far), max(x1, x + far)
      y0, y1 = min(y0, y - far - PIECE_HIGH / 2), max(y1, y + far)
      high, low = max(high, d[3] + PIECE_HIGH), min(low, d[3] + 14)
    end
  end
  x0, y0, x1, y1 = max(0, x0 // 1), max(0, y0 // 1), min(view.viewW, x1), min(view.viewH, y1)
  if x0 >= x1 or y0 >= y1 then return {0, 0, 2, 1}, 0, 0, NONE_FLY end
  local apart = 2
  while ((x1 - x0) // apart + 1) * ((y1 - y0) // apart + 1) > MOST_PLACES do apart = apart + 1 end
  local columns, rows = (x1 - x0) // apart + 1, (y1 - y0) // apart + 1
  return {x0, y0, apart, columns}, (columns * rows) // 1 | 0, high, low
end

-- ---- what is being built: three values each

local AROUND = 12         -- pixels around the unit in which pieces of it may move
local function holograms()
  local list, k, v, of = {}, 0, N.units(), {}
  for i = 1, v.n do of[v.id[i]] = i end
  local view = N.view
  for _, b in ipairs(builds) do
    local i = of[b[1]]
    local built = i and v.built and v.built[i] / 1000 or 1
    if built < 1 then
      local d = UnitDefs[v.type[i]]
      local x, z, foot = v.x[i] - view.scrollX, v.z[i] - view.scrollZ, v.y[i]
      local half = sqrt(d.modelWidth ^ 2 + d.modelLength ^ 2) / 2 + AROUND
      local top, bottom = max(0, z - (foot + d.modelHeight) / 2 - half), min(view.viewH, z - foot / 2 + half)
      local left, right = max(0, x - half), min(view.viewW, x + half)
      if left < right and top < bottom then
        list[k + 1], list[k + 2], list[k + 3], list[k + 4] = left, top, right, bottom
        list[k + 5], list[k + 6], list[k + 7], list[k + 8] = foot, foot + d.modelHeight, built, b[2]
        list[k + 9], list[k + 10], list[k + 11], list[k + 12] = b[3], b[4], b[5], b[1]
        k = k + 12
      end
    end
  end
  return column(list, k), k // 12
end

-- ---- wakes: how far along its ribbon each piece's ends are from the boat

local AlongA, AlongB = {}, {}
local function along()
  local c = asked.wakes[1]
  local ax, ay, bx, by, ha, hb, fa, fb, n = c[1], c[2], c[3], c[4], c[7], c[8], c[9], c[10], c.n
  local from = 1
  while from <= n do
    local to, far = from, 0
    while true do
      local dx, dy = bx[to] - ax[to], by[to] - ay[to]
      AlongA[to] = far
      far = far + sqrt(dx * dx + dy * dy)
      AlongB[to] = far
      if to == n or ax[to + 1] ~= bx[to] or ay[to + 1] ~= by[to] then break end
      to = to + 1
    end
    -- the boat is at the end that is higher
    if at(ha, from) + at(fa, from) < at(hb, to) + at(fb, to) then
      for i = from, to do AlongA[i], AlongB[i] = far - AlongA[i], far - AlongB[i] end
    end
    from = to + 1
  end
  c[11], c[12] = AlongA, AlongB
end

-- ---- what is worked out once for a map, a step or a few in each frame; again when btm has made the pictures anew

local KEPT = {"noise", "relief", "shore", "open", "counts", "beach", "sea"}
local SHORE, OPEN, TONES, TONES_DOWN = 12, 5, 19, 10       -- how many steps each has: three of the shore's in a frame, then two of the tones'
local READY = SHORE // 3 + (TONES + 1) // 2                 -- the frames that all of it takes; the mod's water begins then
local made, step = {}, 0
local function once()
  for _, name in ipairs(KEPT) do
    local times = Shader.made(name)
    if times > (made[name] or 1) then step = 0 end
    made[name] = max(1, times)
  end
  local function chart(name, k) send(name, pack("<ffff", k, 0, 0, 0)) end
  if step == 0 then
    send("tile")
    chart("relief", 0)
  end
  if N.sea <= 0 then step = READY end
  local k = step - SHORE // 3
  if k < 0 then
    for i, name in ipairs {"shore", "shore2", "shore3"} do chart(name, step * 3 + i - 1) end
  elseif step < READY then
    if k < OPEN then chart("open", k) end
    for i, set in ipairs {{"counts", "beach", "sea"}, {"counts2", "beach2", "sea2"}} do
      local tone = 2 * k + i - 1
      if tone < TONES_DOWN then chart(set[1], tone) end
      if tone < TONES then
        chart(set[2], tone)
        chart(set[3], tone)
      end
    end
  end
  step = step + 1
end

-- ---- where the water is: in blocks of the map's picture, so that its steps draw nothing where the view has none

local BLOCK = 64                      -- pixels, which is farther than the coast reaches from the water
local WET_ROWS = 8                    -- of the map's cells looked at in a frame
local wetBlocks, wetWide, wetHigh, wetRow = {}, 0, 0, 0

local function lookForWater()
  local cells, rows = Map.size()
  if wetRow >= rows then return true end
  wetWide, wetHigh = cells * 16 // BLOCK + 1, rows * 16 // BLOCK + 1
  local height, sea = Map.height, N.sea
  for row = wetRow, min(rows, wetRow + WET_ROWS) - 1 do
    for i = 0, wetWide - 1 do
      local deepest = sea
      for x = i * BLOCK, min(cells * 16, (i + 1) * BLOCK) - 1, 16 do
        local y = height(x, row * 16)
        if y and y < deepest then deepest = y end
      end
      if deepest < sea then
        -- the bed shows farther down the picture than the water over it, and the coast is beside both
        for j = max(0, (row * 16 - sea / 2) // BLOCK - 1), min(wetHigh - 1, (row * 16 - deepest / 2) // BLOCK + 1) do
          for k = max(0, i - 1), min(wetWide - 1, i + 1) do wetBlocks[(j * wetWide + k) // 1 | 0] = true end
        end
      end
    end
  end
  wetRow = wetRow + WET_ROWS
  return wetRow >= rows
end

-- The rectangles of the view that have water or its coast, {x, y, wide, high} each: runs of blocks. All of it until the map is known.
local function wetParts(view)
  if not lookForWater() then return {0, 0, view.viewW, view.viewH}, 1 end
  local list, k, ox, oy, w, h = {}, 0, view.scrollX, view.scrollZ, view.viewW, view.viewH
  for j = max(0, oy // BLOCK), min(wetHigh - 1, (oy + h - 1) // BLOCK) do
    local first
    for i = max(0, ox // BLOCK), min(wetWide - 1, (ox + w - 1) // BLOCK) + 1 do
      local wet = i < wetWide and i * BLOCK < ox + w and wetBlocks[j * wetWide + i]
      if wet and not first then first = i end
      if first and not wet then
        local x0, y0 = max(0, first * BLOCK - ox), max(0, j * BLOCK - oy)
        list[k + 1], list[k + 2], list[k + 3], list[k + 4] = x0, y0, min(w, i * BLOCK - ox) - x0, min(h, (j + 1) * BLOCK - oy) - y0
        k, first = k + 4, nil
      end
    end
  end
  return list, k // 4
end

-- ---- the shake: the picture is moved, turned, and made as much larger as it takes for no bare edge to show

local function shaking(ui)
  local x, y, turn = shake[1], shake[2], shake[3]
  local s, c, hx, hy, size = math.sin(turn), math.cos(turn), ui.viewW / 2, ui.viewH / 2, 1
  for i = -1, 1, 2 do
    for j = -1, 1, 2 do
      local dx, dy = i * hx - x, j * hy - y
      size = max(size, abs(c * dx + s * dy) / hx, abs(c * dy - s * dx) / hy)
    end
  end
  return c, s, size, hx, hy
end

function N.shaken(x, y)
  if not shake or not N.shaded() then return 0, 0 end
  local ui = N.view
  local c, s, size, hx, hy = shaking(ui)
  local dx, dy = x - ui.viewX - hx, y - ui.viewY - hy
  return size * (c * dx - s * dy) + shake[1] - dx, size * (s * dx + c * dy) + shake[2] - dy
end

-- ---- the frame

local WAYS = 16           -- that waves in the grass may run: a wind between two of them is a blend of both
local MOST_BEAMS = 240
local FULL_TURN = 2 * math.pi

local function beams()
  local list, k, view = {}, 0, N.view
  local shots, n = N.shots()
  local ox, oy, w, h = view.scrollX, view.scrollZ, view.viewW, view.viewH
  for i = 1, n do
    local s = shots[i]
    if N.isBeam(s) and k < MOST_BEAMS * 4 then
      local ax, ay, bx, by = s.sx - ox, s.sz - s.sh / 2 - oy, s.x - ox, s.z - s.h / 2 - oy
      if max(ax, bx) > -4 and min(ax, bx) < w + 4 and max(ay, by) > -4 and min(ay, by) < h + 4 then
        list[k + 1], list[k + 2], list[k + 3], list[k + 4] = ax, ay, bx, by
        k = k + 4
      end
    end
  end
  return column(list, k), k // 4
end

-- The light that the game's explosions throw, as tags.wgsl takes it: after where the view is in the frame, each one's place and how large its
-- disc is by its age. A weapon's has 12 of them and a part of a unit that blows up 15 larger ones, of two ticks each. The pictures 3 to 8 are
-- of either: then both sizes are given. A splash throws none.
local MOST_DISCS = 32
local function discs()
  local list, k, view, tick = {N.view.viewX, N.view.viewY, 0, 0}, 4, N.view, N.tick
  for _, b in ipairs(N.blasts()) do
    local turn = (tick - b.born + 1) // 2
    if b.picture and b.picture >= 3 and turn < 15 and k < MOST_DISCS * 4 + 4 then
      local x, y = b.x - view.scrollX, b.z - b.h / 2 - view.scrollZ
      if x > -100 and x < view.viewW + 100 and y > -100 and y < view.viewH + 100 then
        list[k + 1], list[k + 2], list[k + 3], list[k + 4] = x, y, turn < 12 and 64 - 4 * turn or 0, b.picture < 9 and 200 - 11 * turn or 0
        k = k + 4
      end
    end
  end
  return column(list, k), k // 4 - 1
end

local LEAST_RADIUS, MOST_LEVELS = 2, 6
local NO_SHADOW = {shadow = 0}
local floorMade, floorX, floorZ             -- when the ground's shape was drawn last, and for which view
local function sendAll(ui)
  local quality = QUALITY[min(level, #QUALITY)]
  if level >= NO_GLOW then glow, flares = nil, {} end
  if level >= NO_WAVES then water, wind, gusts = nil, nil, {} end
  if level >= NO_SUN then shadows = nil end
  once()
  local lights, lightCount, crowd = strongest()
  if level >= NO_LIGHTS then lightCount, crowd = 0, 0 end
  local sun = shadows and shadows[1] > 0
  local marked = count.marks > 0 and level < NO_MARKS
  local stains, blowing = count.stains > 0 and level < NO_MARKS, wind and wind[1] > 0
  local windy = blowing or #gusts > 0
  local wet, wetCount = {}, 0
  if N.sea > 0 then wet, wetCount = wetParts(N.view) end
  wet = step >= READY and wetCount > 0 and (water or count.wakes > 0 and level < NO_WAVES) and column(wet, wetCount * 4) or nil
  local fields = water or {caustics = 0, scale = 48, surf = 0, reach = 0}
  local bend = #rings > 0 or count.hazes > 0
  local ringSum, ringSquares = 0, 0
  for i = 5, #rings, 8 do ringSum, ringSquares = ringSum + rings[i], ringSquares + rings[i] ^ 2 end
  local ringCrowd = crowded(ringSum, ringSquares, 8, 24)

  local hot = false
  for _, c in ipairs(asked.trails) do
    for k = 11, 13 do
      for i = 1, type(c[k]) == "table" and c.n or 1 do hot = hot or at(c[k], i) > 1 end
    end
  end
  local holos, holoCount = "", 0
  if #builds > 0 then holos, holoCount = holograms() end
  local bright = glow and glow[1] > 0
  if not bright then glow = level < NO_GLOW and (hot or holoCount > 0) and {.8, 24} or nil end
  local levels = 0
  if glow then levels = max(2, min(MOST_LEVELS, math.ceil(math.log(max(glow[2], LEAST_RADIUS) / 2, 2)) + 1)) end

  local list, n, standing, flying, low = {}, 0, 0, 0, NONE_FLY
  local trees, flown, places = {}, nil, 0
  local fallen, fallenCount = fallenTrees(trees)
  if sun then
    list, n, standing, flying, low = things(trees)
    local high, least
    flown, places, high, least = pieces()
    flying, low = max(flying, high), min(low, least)
    -- in place of the models' flat ones: the pictures of trees keep theirs
    if N.looks and N.looks() then
      local v = N.units()
      if v.n > 0 then Look.units(v.id, NO_SHADOW) end
      if #lying > 0 then Look.features(lyingX, lyingZ, NO_SHADOW) end
    end
    for _, c in ipairs(asked.shards) do
      for i = 1, c.n do
        local h, size = at(c[3], i), at(c[4], i) * 1.5
        if h + size > flying then flying = h + size end
        if h - size < low then low = h - size end
      end
    end
  end
  local lines, lineCount = beams()
  local thrown, thrownCount = discs()
  local dense = ui.viewW * ui.viewH <= quality[7] and quality[6] or 1

  local g, way = grade or {0, 1, 1, 0, 0, 0, 0}, 0
  if blowing then way = wind[2] / FULL_TURN % 1 * WAYS end
  local first, part = floor(way), way % 1
  local a, b = first / WAYS * FULL_TURN, (first + 1) / WAYS * FULL_TURN
  local params = pack(form(48),
    fields.caustics or 0, fields.scale or 64, fields.surf or 0, fields.reach or 96,
    fields.shallows or 0, wet and 1 or 0, 1, low,
    sun and min(1, shadows[1]) or 0, sun and shadows[2] or 0, sun and 1 or 0, sun and shadows[3] or 0,
    glow and glow[1] or 0, 1 / max(1, levels), lightCount > 0 and 1 or 0, bend and 1 or 0,
    #flares > 0 and 1 or 0, crisp and 1 or 0, marked and 1 or 0, (count.puffs > 0 or count.trails > 0) and 1 or 0,
    quality[1], quality[2], shake and 1 or 0, crowd,
    g[1], g[2], g[3], grade and 1 or 0,
    g[4], g[5], g[6], g[7],
    math.cos(a), math.sin(a), math.cos(b), math.sin(b),
    part * part * (3 - 2 * part), blowing and wind[1] or 0, N.tick / 30, #gusts > 0 and 1 or 0,
    stains and 1 or 0, windy and 1 or 0, ringCrowd, lineCount,
    dense, quality[5], thrownCount, quality[8])

  -- the shape of what shows
  send("tags", params .. lines .. thrown)
  local view = N.view
  local times = Shader.made("floor")
  if step <= 2 or times ~= floorMade or view.scrollX ~= floorX or view.scrollZ ~= floorZ then
    floorMade, floorX, floorZ = times, view.scrollX, view.scrollZ
    send("floor")
  end
  send("shape")
  if fallenCount > 0 then send("fallen", fallen, fallenCount) end
  if count.craters > 0 and lightCount > 0 then send("dents", listed("craters", 4, 0), count.craters) end
  -- what casts shadows
  local plates = count.shards > 0 and listed("shards", 11) .. lowestFirst("shards")
  if sun then
    if n + places > 0 then
      local bytes = column(list, n * 8) .. column(flown, 4)
      send("cast", bytes, n + places)
      send("reach", bytes, n + places)
    end
    if plates then
      send("plates", plates, count.shards)
      send("plate_reach", plates, count.shards)
    end
  end
  -- the water
  if wet then
    send("web", pack("<ffff", quality[8], 0, 0, 0))
    local bytes = params .. wet
    send("surf", bytes, wetCount)
    if count.wakes > 0 then
      along()
      send("wakes", listed("wakes", 12, 0), count.wakes)
    end
    send("waves", bytes, wetCount)
    send("caustics", bytes, wetCount)
    send("around", bytes, wetCount)
  end
  send("water", params)
  -- the ground
  if stains then send("stains", listed("stains", 4, 0), count.stains) end
  if #gusts > 0 then send("gusts", column(gusts, #gusts), #gusts // 8) end
  if blowing then send("breeze", params) end
  if marked then send("marks", listed("marks", 7, 0), count.marks) end
  if stains or windy or marked then send("land", params, ceil(ui.viewW / 32) * ceil(ui.viewH / 32)) end
  if holoCount > 0 then send("holo", holos, holoCount) end
  -- what bends the picture
  if #rings > 0 then
    local bytes = column(rings, #rings)
    send("rings", bytes, #rings // 8)
    if ringCrowd > 0 then send("many", bytes, #rings // 8) end
  end
  if count.hazes > 0 then
    send("heat", listed("hazes", 5, 0), count.hazes)
    send("haze", params)
  end
  -- wreckage and cartridge cases
  if plates then
    send("shards", plates, count.shards)
    send("shard_shapes", plates, count.shards)
    if bright then send("shard_glow", plates, count.shards) end
  end
  if count.cases > 0 then
    local bytes = listed("cases", 10) .. lowestFirst("cases")
    send("cases", bytes, count.cases)
    send("case_shapes", bytes, count.cases)
  end
  send("shade", params)
  -- smoke
  if count.trails > 0 or count.puffs > 0 then
    local lamps, lampCount = "", 0
    if lightCount > 0 then lamps, lampCount = lampsOf(lights, lightCount, 64) end
    if count.trails > 0 then
      local bytes = listed("trails", 13, lampCount) .. lamps
      send("trails", bytes, count.trails)
      if hot then send("trail_glow", bytes, count.trails) end
    end
    if count.puffs > 0 then send("puffs", listed("puffs", 9, lampCount) .. lamps, count.puffs) end
  end
  -- light
  if lightCount > 0 then
    local bytes, m, lit, casters = shown(lights, lightCount, sun and shadows[3] == 1 and (n + places > 0 or plates), quality)
    local work = pack("<ffffffff", dense, low, standing, flying, sun and min(1, shadows[1]) or 0, sun and shadows[2] or 0, quality[1], 0)
    if casters > 0 then send("lit", lit .. work, casters * ceil(ui.viewW / 32) * ceil(ui.viewH / 32)) end
    send("lights", bytes .. work, m)
  end
  if levels > 0 then
    if bright then send("bright") end
    if holoCount > 0 then send("holo_glow", holos, holoCount) end
    local beyond = pack("<ffff", ui.viewX, ui.viewY, ui.screenW - ui.viewX - ui.viewW, ui.screenH - ui.viewY - ui.viewH)
    for i = 2, levels do send("down" .. i, beyond) end
    for i = levels - 1, 1, -1 do send("up" .. i, beyond) end
  end
  if #flares > 0 then send("flares", column(flares, #flares), #flares // 8 * 9) end
  local moved = ""
  if shake then
    local c, s, size, hx, hy = shaking(ui)
    moved = pack("<ffff", c / size, s / size, hx + shake[1], hy + shake[2])
  end
  send("last", params .. moved)
end

function N.sendShaders(ui)
  if not runs then return end
  local ok, e = pcall(sendAll, ui)
  if not ok then
    failures = failures + 1
    Client.log("shaders: " .. tostring(e))
  end
end
