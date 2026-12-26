-- Paint: how every effect gets on the screen. The other scripts ask for lights, puffs, rings and so on here and nowhere else, so that a
-- way to draw them is written once. 04_shaders.lua takes the soft ones from here where btm runs the mod's shaders.
--
-- With the drawing of a released btm, that is with whole pixels of the game's palette, light and smoke are dithered: a pattern of dots that is
-- thinner the fainter the thing is. The ground's marks go under the units, all else over them and under the fog of war. A btm that has
-- the effects pass `Fx` is given the same calls as they are.
--
-- The scripts ask in btm's first draw callback of a frame. What is asked for is kept until its layer is drawn; the lists stay the scripts'.
if Fx and Fx.lights then
  Paint = Fx
  return
end
local N = Slopify
Paint = {}
N.painted = true
-- how many of a kind a frame has at most; each is a few dots here
N.most {rings = 40, wakes = 1500, puffs = 420, marks = 3000, shards = 1400, cases = 400, trails = 500, builds = 60}

local floor, min, max = math.floor, math.min, math.max
-- btm lets a callback run about a million instructions. What the painter may use of them, after the effects that ask in the same one, and
-- what it takes for one of each kind, measured with 200 of them. Those past the budget are left out: a fight that large hides it.
local BUDGET = {430000, 740000, 300000}
local COST = {lights = 280, puffs = 540, marks = 200, stains = 240, wakes = 610, trails = 850, shards = 390, cases = 620}
local purse = 0
local function afford(kind, n)
  local got = min(n, purse // COST[kind])
  purse = purse - got * COST[kind]
  return got
end
local GROUND, WORLD, OVER = 1, 2, 3
local layers = {{}, {}, {}}
local FAILURES = 3        -- after which a kind of thing is drawn no more
local function on(layer, paint)
  local list, failed = layers[layer], 0
  local function safely(...)
    if failed >= FAILURES then return end
    local ok, e = pcall(paint, ...)
    if not ok then
      failed = failed + 1
      Client.log("paint: " .. tostring(e))
    end
  end
  return function(...) list[#list + 1] = {safely, ...} end
end
function N.flush(layer)
  local list = layers[layer]
  purse = BUDGET[layer] - (layer == WORLD and N.spent or 0)       -- 05_models.lua has drawn in the same callback
  N.spent = 0
  for i = 1, #list do
    local call = list[i]
    list[i] = nil
    call[1](table.unpack(call, 2))
  end
end
function N.forget()
  for _, list in ipairs(layers) do
    for i = #list, 1, -1 do list[i] = nil end
  end
end

-- ---- colours

local nearest = N.nearestColour      -- it gives none of the indices below 3, which stand for "nothing" and the two tones of a pattern
-- Of 8 steps a channel all are found as the script loads: in a battle there is no time for it. Of 16 steps a few more in each frame, and
-- until one is found the coarse one stands for it.
local coarse, fine, finding = {}, {}, 0
local MORE = 12
for k = 0, 511 do coarse[k] = nearest((k >> 6) / 7, (k >> 3 & 7) / 7, (k & 7) / 7) end
local function near(r, g, b)
  r, g, b = r * 15 + .5, g * 15 + .5, b * 15 + .5
  r, g, b = r < 0 and 0 or r > 15 and 15 or r // 1 | 0, g < 0 and 0 or g > 15 and 15 or g // 1 | 0, b < 0 and 0 or b > 15 and 15 or b // 1 | 0
  local k = r << 8 | g << 4 | b
  local c = fine[k]
  if c then return c end
  if finding >= MORE then return coarse[(r * 7 + 7) // 15 << 6 | (g * 7 + 7) // 15 << 3 | (b * 7 + 7) // 15] end
  finding = finding + 1
  c = nearest(r / 15, g / 15, b / 15)
  fine[k] = c
  return c
end

-- ---- patterns: round pictures of dots, made for each size and strength as the script loads, and then recoloured by btm, which is quick

local SIZES = {4, 7, 11, 16, 24, 36, 54, 80, 116}
local BAYER = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5}
local KEPT = 110          -- recoloured pictures; btm lets a mod hold 256, with the patterns and the combo counter's

-- For each shape its strengths, up to what part `d` of the radius the dots are at least so dense (0 to 1; nil for nowhere), and within what
-- part they have the second tone.
local SHAPES = {
  light = {4, function(dense) return dense < .8 and 1 - (dense / .8) ^ .5 or nil end, .38},
  puff = {3, function(dense) return dense < .85 and (1 - dense / 1.275) ^ .5 or nil end, 0},
  blot = {2, function(dense) return dense < .8 and 1 - dense / 1.44 or nil end, .45},
}
local patterns = {}
local function pattern(shape, size, strength)
  local steps, reach, inner = SHAPES[shape][1], SHAPES[shape][2], SHAPES[shape][3]
  local r, part, above, below, smoke = SIZES[size], strength / steps, {}, {}, shape == "puff"
  -- how far from the middle each of the 16 places of the pattern has its dots
  local far = {}
  for i = 1, 16 do
    local d = reach((BAYER[i] + .5) / 16 / part)
    far[i] = d and (d * r) ^ 2 or -1
  end
  for y = 0, r do
    local row, up, down, base, yy, mid = {}, {}, {}, (y & 3) * 4 + 1, y * y, (inner * r) ^ 2
    -- smoke is lit from above: the dots of the light tone get fewer from its top to its bottom
    local tilt = y / r * 8.5
    for x = 0, r do
      local dd = x * x + yy
      local place = base + (x & 3)
      local tone = dd < far[place] and (dd < mid and "\2" or "\1") or "\0"
      row[x + 1] = tone
      if smoke and tone == "\1" then
        local grain = BAYER[(place + 5) % 16 + 1]
        up[x + 1], down[x + 1] = grain < 9 + tilt and "\2" or tone, grain < 9 - tilt and "\2" or tone
      else
        up[x + 1], down[x + 1] = tone, tone
      end
    end
    local high, low = table.concat(smoke and up or row), table.concat(smoke and down or row)
    below[y + 1] = low:sub(2):reverse() .. low
    above[r - y + 1] = high:sub(2):reverse() .. high
  end
  above[r + 1] = nil
  return Image.pixels(2 * r + 1, 2 * r + 1, table.concat(above) .. table.concat(below), 0) or false
end
for shape, s in pairs(SHAPES) do
  patterns[shape] = {}
  for size = 1, #SIZES do
    patterns[shape][size] = {}
    for strength = 1, s[1] do patterns[shape][size][strength] = pattern(shape, size, strength) end
  end
end

local pictures, held, turn = {}, 0, 0       -- [key] = {image, used (the turn)}
local function room()
  if held < KEPT then return true end
  local oldest, k
  for key, p in pairs(pictures) do
    if not oldest or p.used < oldest then oldest, k = p.used, key end
  end
  -- one of this very frame may still wait to be drawn
  if oldest == turn then return false end
  Image.free(pictures[k].image)
  pictures[k], held = nil, held - 1
  return true
end
-- The picture of a pattern in two colours, or nil when btm has no more room.
local SHAPE_KEYS = {light = 0, puff = 1, blot = 2}
local function picture(shape, size, strength, c1, c2)
  local k = SHAPE_KEYS[shape] << 24 | size << 20 | strength << 16 | c1 << 8 | c2
  local p = pictures[k]
  if not p then
    local base = patterns[shape][size][strength]
    if not base or not room() then return end
    local first = Image.recolor(base, 1, c1)
    local image = first and Image.recolor(first, 2, c2)
    if first then Image.free(first) end
    if not image then return end
    p = {image = image, xs = {}, ys = {}, n = 0}
    pictures[k], held = p, held + 1
  end
  p.used = turn
  return p
end

local function sizeOf(r)
  for i = 1, #SIZES do
    if r <= SIZES[i] * 1.2 then return i end
  end
  return #SIZES
end
local function strengthOf(shape, a)
  local steps = SHAPES[shape][1]
  return max(1, min(steps, floor(a * steps + .6)))
end

-- Things of one picture go to btm in one call.
local waiting = {}
local function put(p, size, x, y)
  if not p then return end
  if p.n == 0 then waiting[#waiting + 1] = p end
  local n, r = p.n + 1, SIZES[size]
  -- on every second pixel, so that the dots of what moves don't swim
  p.n, p.xs[n], p.ys[n] = n, (x // 2 | 0) * 2 - r, (y // 2 | 0) * 2 - r
end
local function send()
  for i = 1, #waiting do
    local p = waiting[i]
    for k = #p.xs, p.n + 1, -1 do p.xs[k], p.ys[k] = nil, nil end
    Draw.images(p.image, p.xs, p.ys)
    p.n, waiting[i] = 0, nil
  end
end

-- Dots, in a list for each size.
local dots = {}
local function dot(x, y, colour, size)
  local d = dots[size]
  if not d then
    d = {n = 0, {}, {}, {}}
    dots[size] = d
  end
  local n = d.n + 1
  d.n, d[1][n], d[2][n], d[3][n] = n, x // 1 | 0, y // 1 | 0, colour
end
local function sendDots()
  for size, d in pairs(dots) do
    if d.n > 0 then
      for c = 1, 3 do
        local list = d[c]
        for k = #list, d.n + 1, -1 do list[k] = nil end
      end
      Draw.dots(d[1], d[2], d[3], size)
      d.n = 0
    end
  end
end

-- An argument that may be a list or one number for all.
local function at(v, i) if type(v) == "table" then return v[i] end return v end

-- ---- the ground

local DARK = {tread = {.2, .16, .11}, wheel = {.22, .18, .13}, foot = {.2, .16, .11}, scorch = {.07, .06, .05}, oil = {.05, .05, .07}, crater = {.12, .09, .06}}
local RIM = {.40, .31, .18}
local function marks(kind, ax, ay, bx, by, half, phase, alpha, n)
  local c = DARK[kind]
  local dark = near(c[1], c[2], c[3])
  if kind == "scorch" or kind == "oil" or kind == "crater" then
    local rim = kind == "crater" and near(RIM[1], RIM[2], RIM[3]) or dark
    for i = 1, afford("stains", n) do
      local a, size = at(alpha, i), sizeOf(at(half, i))
      if a > .08 then put(picture("blot", size, strengthOf("blot", a), rim, dark), size, at(ax, i), at(ay, i)) end
    end
    return send()
  end
  for i = 1, afford("marks", n) do
    local a, x, y = at(alpha, i), ax[i], ay[i]
    -- a fainter one has fewer dots, and always the same
    if (x // 1 * 7 + y // 1 * 13) % 10 < a * 12 then
      local size = kind == "foot" and 3 or 2
      dot(x, y, dark, size)
      dot((x + bx[i]) / 2, (y + by[i]) / 2, dark, size)
    end
  end
  sendDots()
end
Paint.marks = on(GROUND, marks)
Paint.mark = on(GROUND, function(kind, ax, ay, bx, by, half, phase, alpha) marks(kind, {ax}, {ay}, {bx or ax}, {by or ay}, half, phase, alpha, 1) end)

local FOAM, SPRAY = {.95, .98, 1}, {.6, .75, .85}
Paint.wakes = on(GROUND, function(ax, ay, bx, by, wa, wb, ha, hb, fa, fb, n)
  local white, pale, noise = near(FOAM[1], FOAM[2], FOAM[3]), near(SPRAY[1], SPRAY[2], SPRAY[3]), N.noise
  for i = 1, afford("wakes", n) do
    local x, y, foam, height = at(ax, i), at(ay, i), max(at(fa, i), at(fb, i)), max(at(ha, i), at(hb, i))
    local dx, dy = at(bx, i) - x, at(by, i) - y
    local long = math.sqrt(dx * dx + dy * dy)
    if long > .5 then
      local nx, ny, w = -dy / long, dx / long, at(wa, i)
      if height > .04 then
        -- the two arms of the V
        for side = -1, 1, 2 do dot(x + nx * w * side, y + ny * w * side, foam > .3 and white or pale, foam > .5 and 2 or 1) end
      end
      for k = 1, floor(foam * 3 + noise(i, 5)) do
        local across, along = noise(i, k * 3 + 1) * 2 - 1, noise(i, k * 3 + 2)
        dot(x + dx * along + nx * w * across, y + dy * along + ny * w * across, noise(i, k) < .6 and white or pale, foam > .6 and k == 1 and 2 or 1)
      end
    end
  end
  sendDots()
end)

-- Caustics as glints on the sea, each at its own time.
local GLINT, GLINTS = 32, 420
Paint.water = on(GROUND, function(fields)
  local strength = fields.caustics or 0
  if strength <= 0 or not N.water or N.sea <= 0 then return end
  local ui = N.view
  local bright, noise, wide = near(.75, .95, 1), N.noise, ui.viewW // GLINT + 1
  local all = wide * (ui.viewH // GLINT + 2)
  local each = min(1, GLINTS / all) * min(1, strength * .5)
  local x0, z0 = ui.scrollX // GLINT, ui.scrollZ // GLINT
  for k = 0, all - 1 do
    local cx, cz = x0 + k % wide, z0 + k // wide
    local seed = cx * 977 + cz
    local time = N.tick + noise(seed, 1) * 40
    local beat = time // 40 | 0
    if noise(seed, beat + 2) < each then
      local x, y = (cx + noise(seed, beat + 3)) * GLINT, (cz + noise(seed, beat + 4)) * GLINT
      local ground = Map.height(x // 1 | 0, (y + N.sea / 2) // 1 | 0)
      if ground and ground < N.sea - 2 then
        local part = time % 40 / 40
        local sx, sy, reach = x - ui.scrollX + ui.viewX, y - ui.scrollZ + ui.viewY, floor(3 * math.sin(part * math.pi) + .5)
        for d = -reach, reach do dot(sx + d * 2, sy + (d % 2), bright, 1) end
      end
    end
  end
  sendDots()
end)

-- ---- the world

-- Lights: the strongest, as long as they cover the view no more than so often.
local COVER, MOST_LIGHTS = 1.6, 140
local value = {}
Paint.lights = on(WORLD, function(x, y, radius, r, g, b, h, n)
  n = afford("lights", n)
  for i = 1, n do value[i] = min(63, max(r[i], g[i], b[i]) * radius[i] * .3) end
  local level, left = N.cut(value, n, MOST_LIGHTS)
  local area = COVER * N.width * N.height
  for i = 1, n do
    local v = floor(value[i])
    if v == level then left = left - 1 end
    local peak = max(r[i], g[i], b[i])
    if (v > level or v == level and left >= 0) and peak > .08 and area > 0 then
      local size = sizeOf(radius[i] * .72)
      area = area - 3 * SIZES[size] ^ 2
      -- few colours, so that lights share pictures
      local function tone(c) return floor(c / peak * 3 + .5) / 3 end
      local tr, tg, tb = tone(r[i]), tone(g[i]), tone(b[i])
      put(picture("light", size, strengthOf("light", peak * .55), near(tr, tg, tb), near(.5 + tr / 2, .5 + tg / 2, .5 + tb / 2)), size, x[i], y[i])
    end
  end
  send()
end)
Paint.glow = function() end        -- what shines has its lights already

Paint.puffs = on(WORLD, function(x, y, h, radius, alpha, r, g, b, seed, n)
  for i = 1, afford("puffs", n) do
    local a = at(alpha, i)
    if a > .06 then
      local size = sizeOf(at(radius, i))
      local pr, pg, pb = min(1, at(r, i)), min(1, at(g, i)), min(1, at(b, i))
      local function tone(c, by) return floor(min(1, c * by) * 5 + .5) / 5 end
      put(picture("puff", size, strengthOf("puff", a), near(tone(pr, .7), tone(pg, .7), tone(pb, .7)), near(tone(pr, 1.15), tone(pg, 1.15), tone(pb, 1.15))), size, at(x, i), at(y, i))
    end
  end
  send()
end)

Paint.trails = on(WORLD, function(ax, ay, bx, by, wa, wb, ha, hb, aa, ab, r, g, b, n)
  local noise = N.noise
  for i = 1, afford("trails", n) do
    local x, y, a, w = at(ax, i), at(ay, i), (at(aa, i) + at(ab, i)) / 2, (at(wa, i) + at(wb, i)) / 2
    local dx, dy = at(bx, i) - x, at(by, i) - y
    local long = math.sqrt(dx * dx + dy * dy)
    local colour, count = near(at(r, i), at(g, i), at(b, i)), min(24, floor(long * a * min(3, .5 + w * .3) * .5 + noise(i, 3)))
    for k = 1, count do
      local t, off = (k - noise(i, k)) / count, (noise(k, i) * 2 - 1) * w * .8
      dot(x + dx * t - (long > 0 and dy / long * off or 0), y + dy * t + (long > 0 and dx / long * off or 0), colour, w > 3 and 2 or 1)
    end
  end
  sendDots()
end)

-- A plate that turns shows more or less of itself.
Paint.shards = on(WORLD, function(x, y, h, size, a1, a2, a3, r, g, b, heat, n)
  local cos, abs = math.cos, math.abs
  for i = 1, afford("shards", n) do
    local hot, show = at(heat, i), .45 + .55 * abs(cos(at(a1, i)))
    local shade = .6 + .5 * abs(cos(at(a3, i)))
    local side = max(1, min(9, floor(at(size, i) * show + .5)))
    local px, py = at(x, i), at(y, i)
    dot(px, py, near(at(r, i) * shade + hot, at(g, i) * shade + hot * .55, at(b, i) * shade + hot * .15), side)
    if side > 3 then dot(px - 1, py - 1, near(at(r, i) * 1.3 + hot, at(g, i) * 1.3 + hot * .8, at(b, i) * 1.3 + hot * .3), side // 2) end
  end
  sendDots()
end)

Paint.cases = on(WORLD, function(x, y, h, long, angle, r, g, b, thick, alpha, n)
  for i = 1, afford("cases", n) do
    if at(alpha, i) > .3 then
      local l, a = max(2, at(long, i)) / 2, at(angle, i)
      local dx, dy, px, py = math.cos(a) * l, math.sin(a) * l, at(x, i), at(y, i)
      local wide = max(1, min(4, floor(l * 2 * at(thick, i) + .5)))
      for k = 0, 2 do
        local t = k - 1
        dot(px + dx * t * .7, py + dy * t * .7, near(at(r, i) * (1.1 - .3 * k), at(g, i) * (1.1 - .3 * k), at(b, i) * (1.1 - .3 * k)), wide)
      end
    end
  end
  sendDots()
end)

-- A shockwave can't bend the picture here: it is a bright edge with a dark one behind it, broken up as it gets weak.
Paint.ring = on(WORLD, function(x, y, radius, width, strength)
  x, y = x // 1 | 0, y // 1 | 0
  local r, back = floor(radius), floor(radius - 2 - width * .12)
  if r < 2 or r > 2000 then return end
  local dashes = strength < 8 and max(6, min(240, floor(r * (.15 + strength * .04)))) or nil
  Draw.circle(x, y, r, near(1, .97, .85), dashes)
  if strength > 5 then Draw.circle(x, y, r - 1, near(.95, .85, .6), dashes) end
  if back > 2 then Draw.circle(x, y, back, near(.25, .22, .2), max(6, min(240, floor(r * .25)))) end
end)

-- A lens flare: a star, a long streak, and ghosts on the line through the middle of the view.
local GHOSTS = {{-.35, .22}, {.45, .16}, {1.3, .3}}
Paint.flare = on(WORLD, function(x, y, size, strength, r, g, b)
  if strength < .12 then return end
  local ui, bright, soft = N.view, near(1, .5 + g / 2, .5 + b / 2), near(r, g, b)
  local px, py, reach = x // 1 | 0, y // 1 | 0, floor(size * min(1.4, .4 + strength * .6))
  local thin = max(1, floor(size * strength * .02))
  Draw.fill(px - reach, py, px + reach + 1, py + 1, soft)
  Draw.fill(px - reach // 2, py - thin // 2, px + reach // 2 + 1, py + thin // 2 + 1, bright)
  Draw.fill(px, py - reach // 4, px + 1, py + reach // 4 + 1, bright)
  if strength < .5 then return end
  local mx, my = ui.viewX + ui.viewW / 2, ui.viewY + ui.viewH / 2
  for _, ghost in ipairs(GHOSTS) do
    local at = sizeOf(size * ghost[2])
    put(picture("light", at, 1, soft, soft), at, mx + (mx - x) * ghost[1], my + (my - y) * ghost[1])
  end
  send()
end)

-- The commander that falls: btm can't lift a unit here, so what falls is a ball of fire, and the commander stands where it will hit.
Paint.lift = on(WORLD, function(unit, up)
  local v = N.units()
  for i = 1, up > 4 and v.n or 0 do
    if v.id[i] == unit then
      local x, y = N.screen(v.x[i], v.z[i], v.y[i] + up)
      local size = sizeOf(20)
      put(picture("puff", size, 3, near(1, .35, .05), near(1, .85, .4)), size, x, y)
      return send()
    end
  end
end)
Paint.topples = function() end
Paint.wind = function() end        -- plants can't sway here, but their leaves fly

-- What is being built: its owner's colour in lines over it, and one that scans up and down.
Paint.build = on(WORLD, function(unit, strength, r, g, b)
  local v = N.units()
  for i = 1, v.n do
    if v.id[i] == unit then
      local d = UnitDefs[v.type[i]]
      local x, y = N.screen(v.x[i], v.z[i], v.y[i])
      local wide, tall = d.modelWidth / 2, d.modelLength / 2 + d.modelHeight / 2
      local colour, light = near(r, g, b), near(.5 + r / 2, .5 + g / 2, .5 + b / 2)
      local x0, x1, bottom = floor(x - wide), floor(x + wide) + 1, floor(y + d.modelLength / 2)
      for line = N.tick // 2 % 4, floor(tall), strength > 1 and 4 or 8 do Draw.fill(x0, bottom - line, x1, bottom - line + 1, colour) end
      local scan = bottom - floor(tall * (.5 + .5 * math.sin((N.tick + unit * 7) * .12)))
      Draw.fill(x0 - 3, scan, x1 + 3, scan + 2, light)
      return
    end
  end
end)

-- ---- the whole view

-- A flash as a pattern of dots over the view and its fog, never all of it.
local TILE, tiles = 64, {}
local FLASHES = 8
Paint.grade = on(OVER, function(fields)
  local f = fields.flash
  if not f or f[4] < .06 then return end
  local colour, strength = near(f[1], f[2], f[3]), max(1, min(FLASHES, floor(f[4] * FLASHES + .5)))
  local key = strength << 8 | colour
  if not tiles[key] then
    for k, image in pairs(tiles) do Image.free(image) tiles[k] = nil end
    local rows = {}
    for y = 0, 3 do
      local row = {}
      for x = 0, 3 do row[x + 1] = strength * 2 > BAYER[y * 4 + x + 1] and string.char(colour) or "\0" end
      rows[y + 1] = table.concat(row):rep(TILE // 4)
    end
    tiles[key] = Image.pixels(TILE, TILE, table.concat(rows):rep(TILE // 4), 0)
  end
  local ui, xs, ys = N.view, {}, {}
  for y = ui.viewY, ui.viewY + ui.viewH - 1, TILE do
    for x = ui.viewX, ui.viewX + ui.viewW - 1, TILE do xs[#xs + 1], ys[#ys + 1] = x, y end
  end
  if tiles[key] then Draw.images(tiles[key], xs, ys) end
end)

-- The shake moves the camera itself, by whole pixels, and always puts back what it moved. So a click still hits what it is on. It rests
-- while the player does something with the mouse, as a box, a building's place or a drag would jump.
local SHAKE, FARTHEST = .5, 26
local wantX, wantY, offX, offY = 0, 0, 0, 0
function Paint.shake(x, y)
  wantX, wantY = max(-FARTHEST, min(FARTHEST, floor(x * SHAKE + .5))), max(-FARTHEST, min(FARTHEST, floor(y * SHAKE + .5)))
end
local BUILD = 14
function N.moveCamera(ui)
  local x, y = wantX, wantY
  wantX, wantY = 0, 0
  if ui.covered or ui.dialog or ui.left or ui.right or ui.box or ui.mode == BUILD then x, y = 0, 0 end
  if x == offX and y == offY then return end
  local baseX, baseY = ui.scrollX - offX, ui.scrollZ - offY
  local wide, deep = Map.size()
  -- not past an edge, where btm would hold the camera and the way back would be another
  if baseX + x < 0 or baseX + x > wide * 16 - ui.viewW then x = 0 end
  if baseY + y < 0 or baseY + y > deep * 16 - ui.viewH then y = 0 end
  UI.camera(baseX + x + ui.viewW // 2, baseY + y + ui.viewH // 2)
  offX, offY = x, y
end

function N.nextTurn() turn, finding = turn + 1, 0 end
