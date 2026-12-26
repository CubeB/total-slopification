-- Hitmarkers: where a shot of the player's own strikes an enemy, a white X snaps on, with a dry double tick. A kill's is larger and
-- red-gold, with a fuller sound. From the middle of the slider on damage floats up from them, and scores that nobody asked for.
--
-- The marks are small pictures made here: hard pixels in the game's colours. Hits close together share a mark, and so do marks a
-- number, so that a big battle stays readable at level 0.

local N = Slopify
local MAX_MARKS, MAX_TEXTS = 110, 44
local LIFE, KILL_LIFE = 10, 17              -- ticks
local TEXT_LIFE = 26
local AGAIN = 3                             -- ticks after which a new hit makes a mark snap again
local YOUNG = 5                             -- a mark is not replaced before this age
local ROWS = 100                            -- hits looked at in a tick, but for kills
local TILTS = 5
local BUILDS = 2                            -- pictures made in a tick, at most
-- The steps of a mark, by its age: how large it is, where its strokes begin (0 at the inner end, 1 at the outer one), and its shade.
local STEPS = {{1.75, 0, 1}, {1.25, 0, 1}, {1, 0, 1}, {1, .22, 2}, {1, .5, 3}}
local WHITE = {{1, 1, 1}, {.78, .78, .78}, {.5, .5, .5}}
local GOLD, RED = {{1, .85, .25}, {.85, .6, .15}, {.55, .35, .1}}, {{1, .15, .05}, {.75, .1, .05}, {.45, .08, .05}}
local WORDS = {"+100", "+420", "+1337", "NICE", "OOF", "360", "x9001", "HEADSHOT", "+69", "MLG", "SLOPPED", "WOW", "+0.5", "GG", "NO SCOPE"}
local KILL_WORDS = {"+100", "SLOPPED", "+500", "GET SLOPPED", "+1000", "REKT", "+9001", "DELETED"}

-- ---- the pictures

-- The palette's nearest colour to one wanted, never the clear one.
local CLEAR = 1
local near = {}
local function colour(c)
  local found = near[c]
  if found then return found end
  local least = 9
  for i = 0, 255 do
    if i ~= CLEAR then
      local r, g, b = N.paletteColour(i)
      local d = (r - c[1]) ^ 2 + (g - c[2]) ^ 2 + (b - c[3]) ^ 2
      if d < least then found, least = i, d end
    end
  end
  near[c] = found
  return found
end

local BLACK = {0, 0, 0}
local pictures, madeFor, made = {}, nil, 0
local tall = 960                            -- the view's height

-- How large marks are now: in steps, as each needs pictures of its own.
local function size()
  return math.max(.75, tall / 960) * ({1, 1.3, 1.65})[math.min(3, 1 + N.level // 34)]
end

-- They are forgotten when their size has changed.
local function forget()
  for _, p in pairs(pictures) do Image.free(p.image) end
  pictures = {}
end

local function make(kill, tilt, step)
  local unit, s = size(), STEPS[step]
  local scale = unit * s[1] * (kill and 1.45 or 1)
  local from, to = 4 * scale, 13.5 * scale
  from = from + (to - from) * s[2]
  local thick = math.max(2, math.floor(unit * (kill and 2.9 or 2.1) * (step == 1 and 1.3 or 1) + .5))
  local half = math.ceil(to) + thick
  local w = 2 * half + 1
  local pixels, n = {CLEAR}, 1
  while n < w * w do
    table.move(pixels, 1, math.min(n, w * w - n), n + 1)
    n = n + n
  end
  local function dot(x, y, side, c)
    local x0, y0 = math.floor(x - side / 2 + .5) + half, math.floor(y - side / 2 + .5) + half
    for py = y0, y0 + side - 1 do
      for px = py * w + x0 + 1, py * w + x0 + side do pixels[px] = c end
    end
  end
  local lean = (tilt - (TILTS + 1) / 2) / (TILTS // 2) * Slop(.13, .5)
  for pass = 1, 2 do
    for k = 0, 3 do
      local a = math.pi / 4 + k * math.pi / 2 + lean
      local dx, dy = math.cos(a), math.sin(a)
      for d = 0, math.floor(to - from) do
        local r = from + d
        if pass == 1 then
          dot(dx * r, dy * r, thick + 2, colour(BLACK))
        else
          dot(dx * r, dy * r, thick, colour((not kill and WHITE or d < (to - from) * .5 and GOLD or RED)[s[3]]))
        end
      end
    end
  end
  local rows = {}
  for y = 0, w - 1 do rows[y + 1] = string.char(table.unpack(pixels, y * w + 1, y * w + w)) end
  local image = Image.pixels(w, w, table.concat(rows), CLEAR)
  return image and {image = image, half = half}
end

-- The picture of a mark's step; nil when too many were made in this tick already.
local function picture(kill, tilt, step)
  local key = (kill and 100 or 0) + tilt * 10 + step
  local p = pictures[key]
  if not p and made < BUILDS then
    made = made + 1
    p = make(kill, tilt, step)
    pictures[key] = p
  end
  return p
end

-- Makes one of those still missing, so that they are there when they are needed.
local coming = 0
local function prepare()
  if coming >= 2 * TILTS * #STEPS then return end
  picture(coming % 2 == 1, coming // 2 % TILTS + 1, coming // (2 * TILTS) + 1)
  coming = coming + 1
end

local function renew()
  tall = N.height
  local look = math.floor(size() * 64) * 128 + N.level // 34
  if look == madeFor then return end
  forget()
  madeFor, coming = look, 0
end

-- ---- the marks and the numbers

local marks, texts = {}, {}
local grid = {}                             -- [place] = the last mark made there
local killed = {}                           -- [unit] = the tick of its kill's mark
local nextText = 0

local function lifeOf(m) return m.kill and KILL_LIFE or LIFE end

-- A place in the list for a new mark: a few are looked at in turn, for one that is over or at least not young. A mere hit doesn't
-- take a kill's. Nil when there is none: the storm goes by without that one.
local turn = 0
local function place(kill, most)
  if #marks < most then
    marks[#marks + 1] = {}
    return marks[#marks]
  end
  for _ = 1, kill and 12 or 3 do
    turn = turn % most + 1
    local m = marks[turn]
    local age = N.tick - m.snap
    if age < 0 or age >= lifeOf(m) or age >= YOUNG and (kill or not m.kill) then return m end
  end
end

local function floating(x, z, h, words, kill)
  local most = math.floor(Slop(-10, MAX_TEXTS / 1.1))
  if most <= 0 then return end
  nextText = nextText % most + 1
  local t = texts[nextText] or {}
  texts[nextText] = t
  t.x, t.z, t.h, t.born, t.words, t.kill = x + math.random(-8, 8), z, h, N.tick, words, kill
  t.drift = (math.random() - .5) * Slop(.4, 3)
  return t
end

local function say(m, damage)
  m.damage = m.damage + damage
  -- a mark's number goes on counting while it is young
  local t = m.text
  if t and t.of == m.id and N.tick - t.born < 9 and t.number and not m.kill then
    if m.damage > 0 then t.words = tostring(m.damage) end
    return
  end
  local words
  if m.kill then
    words = KILL_WORDS[math.random(#KILL_WORDS)]
  elseif m.damage <= 0 or math.random() < Slop(-.5, .7) then
    if math.random() > Slop(-.3, .8) then return end
    words = WORDS[math.random(#WORDS)]
  end
  t = floating(m.x, m.z, m.h, words or tostring(m.damage), m.kill)
  m.text = t
  if t then t.of, t.number = m.id, not words end
end

local serial = 0
local function strike(x, z, h, damage, kill)
  local tick, cell = N.tick, Slop(30, 9)
  local cx, cz = x // cell, z // cell
  -- the cell's own mark, or one just over its nearest border
  local nx, nz = x % cell < cell / 2 and cx - 1 or cx + 1, z % cell < cell / 2 and cz - 1 or cz + 1
  local m
  for i = 1, 4 do
    local key = (i % 2 == 1 and cx or nx) * 65536 + (i < 3 and cz or nz)
    local g = grid[key]
    if g and g.key == key and tick - g.snap < lifeOf(g) and tick >= g.snap then
      m = g
      break
    end
  end
  if m and (kill or not m.kill) then
    if kill and not m.kill then m.kill, m.snap, m.text = true, tick, nil end
    if tick - m.snap >= AGAIN then
      m.snap, m.tilt = tick, math.random(TILTS)
    end
  elseif not m then
    m = place(kill, math.min(MAX_MARKS, math.floor(Slop(14, 90))))
    if not m then return end
    serial = serial + 1
    m.id, m.x, m.z, m.h, m.snap, m.kill, m.tilt, m.damage, m.text = serial, x, z, h, tick, kill, math.random(TILTS), 0, nil
    m.key = cx * 65536 + cz
    grid[m.key] = m
  end
  say(m, damage)
end

-- ---- the sound

local HITS, KILLS = {}, {}
for i = 1, 4 do HITS[i] = "sounds/slop_hit" .. i .. ".wav" end
for i = 1, 2 do KILLS[i] = "sounds/slop_kill" .. i .. ".wav" end
local worn = 0                              -- how much it has ticked of late: a long battle ticks more slowly and softly
local hitAt, killAt, lastHit = -1000, -1000, 0

local function sound(hit, kill)
  local tick = N.tick
  worn = worn * .985 ^ N.steps
  if hitAt > tick then hitAt, killAt = -1000, -1000 end
  local random = math.random
  if kill and tick - killAt >= Slop(7, 4) then
    killAt, hitAt = tick, tick
    N.sound(KILLS[random(#KILLS)], .55 / (1 + worn * .12) * (.95 + .1 * random()), kill.x, kill.z)
    worn = worn + 1
  elseif hit and tick - hitAt >= math.min(9, Slop(3, 2) + worn * .4 + random(0, 1)) then
    hitAt = tick
    lastHit = (lastHit + random(0, #HITS - 2)) % #HITS + 1            -- never the same twice
    N.sound(HITS[lastHit], .5 / (1 + worn * .09) * (.87 + .1 * random()), hit.x, hit.z)
    worn = worn + 1
  end
end

N.on("frame", "hitmarkers", function()
  local tick = N.tick
  made = 0
  if madeFor then prepare() end
  local hits = N.hits and N.hits() or {}
  local heard, heardKill
  local looked, first = 0, #hits > ROWS and math.random(0, #hits - 1) or 0
  local scatter = Slop(-.5, 1.6)
  for i = 1, #hits do
    local h = hits[(first + i - 1) % #hits + 1]
    looked = looked + 1
    if h.kill or looked <= ROWS then
      local x, y = N.screen(h.x, h.z, h.y)
      if N.visible(x, y, 0) then
        if h.kill then
          heardKill = h
          killed[h.target] = tick
        else
          heard = h
        end
        strike(h.x, h.z, h.y, h.damage, h.kill)
        -- and some more around it, for nothing
        for _ = 1, looked < 12 and math.floor(scatter + math.random()) or 0 do
          strike(h.x + math.random(-45, 45), h.z + math.random(-45, 45), h.y, 0, false)
        end
      end
    end
  end
  -- the kills that no single hit was seen to make
  for _, d in ipairs(N.deaths()) do
    if d.byMe and not killed[d.id] then
      local x, y = N.screen(d.x, d.z, d.y)
      if N.visible(x, y, 0) then
        heardKill = d
        strike(d.x, d.z, d.y, 0, true)
      end
    end
  end
  for id, at in pairs(killed) do
    if tick - at > 60 or tick < at then killed[id] = nil end
  end
  if tick % 64 == 0 then
    for key, m in pairs(grid) do
      if m.key ~= key or tick - m.snap >= KILL_LIFE then grid[key] = nil end
    end
  end
  sound(heard, heardKill)
end)

local RAINBOW = {{1, .2, .2}, {1, .6, .1}, {1, 1, .2}, {.3, 1, .3}, {.3, .9, 1}, {.5, .5, 1}, {1, .4, 1}}

local function step(age, life)
  if age < 2 then return age + 1 end
  local left = life - age
  return left <= 2 and 5 or left <= 4 and 4 or 3
end

local kills = {}
N.on("over", "hitmarkers", function()
  local tick, floor, image = N.tick, math.floor, Draw.image
  local left, top, right, bottom, ox, oy = N.edges()
  renew()
  -- hits first, kills over them
  local late = 0
  for i = 1, #marks + #marks do
    local m = marks[i] or kills[i - #marks]
    if not m then break end
    local kill, age = m.kill, tick - m.snap
    if kill and i <= #marks then
      late = late + 1
      kills[late] = m
    elseif age >= 0 and age < (kill and KILL_LIFE or LIFE) then
      local x, y = ox + m.x, oy + m.z - m.h / 2
      if x + 40 > left and x - 40 < right and y + 40 > top and y - 40 < bottom then
        local p = picture(kill, m.tilt, step(age, kill and KILL_LIFE or LIFE))
        local dx, dy = N.shaken(x, y)
        if p then image(p.image, floor(x + dx) - p.half, floor(y + dy) - p.half) end
      end
    end
  end
  for i = 1, late do kills[i] = nil end
  local font = N.height < 700 and "small" or "normal"
  local wild, black = N.level >= 75, colour(BLACK)
  for i = 1, #texts do
    local t = texts[i]
    local age = tick - t.born
    if age >= 0 and age < TEXT_LIFE then
      local x, y = ox + t.x + t.drift * age, oy + t.z - t.h / 2
      -- up fast, then slowly
      x, y = floor(x), floor(y - 14 - 34 * (1 - (1 - age / TEXT_LIFE) ^ 2.5))
      if x > left and x < right and y > top and y < bottom then
        local shade = wild and RAINBOW[(i + age // 3) % #RAINBOW + 1] or t.kill and (age % 6 < 3 and GOLD or RED)[1]
          or WHITE[age < TEXT_LIFE - 9 and 1 or age < TEXT_LIFE - 4 and 2 or 3]
        local dx, dy = N.shaken(x, y)
        x, y = floor(x + dx), floor(y + dy)
        Draw.text(x + 1, y + 1, t.words, black, font)
        Draw.text(x, y, t.words, near[shade] or colour(shade), font)
      end
    end
  end
end)
