-- Scorched battlefields: explosions on land burn the ground, and what dies there leaves an oil stain and a fire that burns for a while.
--
-- A mark is made where the player saw it happen, and stays. One that falls onto a larger one only feeds that, and a large one swallows
-- the small ones under it, so that the ground fills up with burns and doesn't just turn black.
if not Paint.marks or not Paint.puffs or not Paint.trails then return end      -- the btm that has trails has the marks "scorch" and "oil"
local N = Slopify

local MAX_MARKS = 450     -- with more, the smallest and oldest fade out
local ROOM = 40           -- and so many places are kept free by that
local MAX_FIRES, MAX_PUFFS = 40, 160
local SQUARE = 96         -- pixels: the marks are kept by squares of the map
local NEAR = .55          -- two marks are one when their middles are nearer than this part of the larger's radius
local GROWTH = 1.5        -- as much as a mark can grow by what falls on it
local SHOWS = 5           -- ticks after its start that an explosion has shown its size, and hides that its mark appears
local LATE = 60           -- one older than this burns nothing any more: the effect was off
local SMALL = 26          -- pixels: a burn with a smaller radius heals; a larger one, and oil, stay for the match
local AIR = 24            -- pixels over the ground: what is higher doesn't touch it
local EASE = 14           -- ticks in which a mark appears
local LEAVE = 75          -- and in which one goes that has to
local REBUILD = 3         -- ticks between two looks for the marks in view

local marks, squares = {}, {}
local floor, min, max, sin = math.floor, math.min, math.max, math.sin

local function square(x, y) return (y // SQUARE + 8) * 4096 + x // SQUARE + 8 end

local function drop(i)
  local m = marks[i]
  local all = squares[m.square]
  for k = 1, #all do
    if all[k] == m then
      all[k] = all[#all]
      all[#all] = nil
      break
    end
  end
  if #all == 0 then squares[m.square] = nil end
  marks[i] = marks[#marks]
  marks[#marks] = nil
end

-- Burns the ground at a place in flat map positions, or stains it.
local function mark(kind, x, y, radius, alpha)
  local tick, own = N.tick, square(x, y)
  local crowd = 0
  for row = -4096, 4096, 4096 do
    for column = -1, 1 do
      local all = squares[own + row + column]
      for k = 1, all and #all or 0 do
        local m = all[k]
        if m.kind == kind and not m.ends then
          local dx, dy = m.x - x, m.y - y
          local far, larger = dx * dx + dy * dy, max(m.radius, radius)
          if far < (NEAR * larger) ^ 2 then
            if m.radius >= radius * .8 then
              m.radius = min(m.most, math.sqrt(m.radius ^ 2 + .15 * radius ^ 2))
              m.alpha = m.alpha + (1 - m.alpha) * .15 * min(1, radius / m.radius)
              m.last = tick
              return
            end
            m.ends = tick + LEAVE
          elseif far < larger * larger * 2 then
            crowd = crowd + 1
          end
        end
      end
    end
  end
  if #marks >= MAX_MARKS then
    -- full: the least of all makes room at once, if this is a larger one
    local least, at = radius, nil
    for i = 1, #marks do
      local size = marks[i].ends and marks[i].radius * .2 or marks[i].radius
      if size < least then least, at = size, i end
    end
    if not at then return end
    drop(at)
  end
  local m = {kind = kind, x = x, y = y, radius = radius, shown = radius, most = min(250, radius * GROWTH), alpha = alpha / (1 + .12 * crowd),
    born = tick, last = tick, square = own}
  marks[#marks + 1] = m
  local all = squares[own]
  if not all then
    all = {}
    squares[own] = all
  end
  all[#all + 1] = m
end

-- For the others, whose own explosions (Slopify.addBlast) leave no mark: burns the ground around a place of the map, as an explosion does there.
function N.scorch(x, z, radius)
  local ground = N.ground(x // 1, z // 1)
  if ground and ground >= N.sea and not N.off.scorch then mark("scorch", x, z - ground / 2, min(250, radius), .95) end
end

-- What stands on the ground there: its height, or nothing for the sea and the air.
local function land(x, z, h)
  local ground = N.ground(x // 1, z // 1)
  if ground and ground >= N.sea and h - ground < AIR then return ground end
end

local burnt = setmetatable({}, {__mode = "k"})      -- [explosion] = the tick it began: the tables are used again for later ones
local fires = {}

local function burn(tick)
  local blasts = N.blasts()
  for i = 1, #blasts do
    local b = blasts[i]
    if burnt[b] ~= b.born and (tick - b.born >= SHOWS or b.seen < tick) then
      burnt[b] = b.born
      -- the drop has a crater of its own, and is to be seen alone
      if not b.own and not N.dropping and not b.splash and b.size >= 12 and tick - b.born < LATE and land(b.x, b.z, b.h) then
        mark("scorch", b.x, b.z - b.h / 2, max(9, min(Slop(120, 200), b.size * Slop(.4, .62))), min(.95, .45 + b.size / 260))
      end
    end
  end
end

local function wreck(u, tick)
  local d = UnitDefs[u.type]
  local ground = d and land(u.x, u.z, u.y)
  if not ground then return end
  local wide = 8 * max(d.footprintX, d.footprintZ)
  mark("oil", u.x + math.random(-3, 3), u.z - ground / 2 + math.random(-3, 3), min(90, (6 + wide * .75) * Slop(1, 1.7)), .85)
  if #fires == MAX_FIRES then table.remove(fires, 1) end
  local size = min(2.4, .55 + wide / 40)
  fires[#fires + 1] = {x = u.x, z = u.z, h = ground, size = size, wide = wide, born = tick, life = floor(Slop(300, 800) * (.7 + .3 * size) * (.8 + .4 * math.random())),
    seed = math.random(1, 4096)}
end

-- Lets the least of the marks go when there are too many: a level for each by its size, and lower with its age.
local worth = {}
local function thin(tick)
  local n = 0
  for i = 1, #marks do
    local m = marks[i]
    if m.ends then worth[i] = 0 else
      n = n + 1
      worth[i] = 1 + min(61, m.radius * .6 / (1 + (tick - m.last) / 9000))
    end
  end
  if n <= MAX_MARKS - ROOM then return end
  local level, room = N.cut(worth, #marks, MAX_MARKS - ROOM)
  for i = 1, #marks do
    local l = worth[i] // 1
    if l == level and room > 0 then
      room = room - 1
    elseif l <= level and not marks[i].ends then
      marks[i].ends = tick + LEAVE
    end
  end
end

N.on("frame", "scorch", function()
  local tick = N.tick
  burn(tick)
  if not N.dropping then
    local dead = N.deaths()
    for i = 1, #dead do wreck(dead[i], tick) end
  end
  for i = #fires, 1, -1 do
    if tick - fires[i].born > fires[i].life * 1.6 then table.remove(fires, i) end
  end
  if tick % 16 == 0 then
    local heals = Slop(1800, 9000)
    for i = #marks, 1, -1 do
      local m = marks[i]
      if not m.ends and m.kind == "scorch" and m.radius < SMALL and tick - m.last > heals then m.ends = tick + 4 * LEAVE end
      if m.ends and tick >= m.ends then drop(i) end
    end
    if #marks > MAX_MARKS - ROOM then thin(tick) end
  end
end)

-- ---- the frame's lists

local list, shown = {}, {}
for _, kind in ipairs {"scorch", "oil"} do shown[kind] = {n = 0, {}, {}, {}, {}} end      -- x, y, radius, alpha

local function lay(tick)
  for _, s in pairs(shown) do s.n = 0 end
  local strong = Slop(.85, 1)
  local left, top, right, bottom, ox, oy = N.edges()
  for i = 1, #marks do
    local m = marks[i]
    m.shown = m.shown + (m.radius - m.shown) * .3
    local radius = m.shown
    local x, y, reach = m.x + ox, m.y + oy, radius * 2.3         -- the rays reach out further than the radius
    if x + reach > left and x - reach < right and y + reach > top and y - reach < bottom then
      local alpha = strong * m.alpha * min(1, (tick - m.born + 1) / EASE)
      if m.ends then alpha = alpha * max(0, min(1, (m.ends - tick) / LEAVE)) end
      local s = shown[m.kind]
      local n = s.n + 1
      s.n = n
      s[1][n], s[2][n], s[3][n], s[4][n] = x, y, min(256, radius), min(1, alpha)
    end
  end
end

local puffs, air, seen = 0, {}, {}
local left, top, right, bottom, ox, oy = 0, 0, 0, 0, 0, 0
local X, Y, H, Radius, Alpha, Red, Green, Blue, Seed = {}, {}, {}, {}, {}, {}, {}, {}, {}
local function puff(x, z, h, radius, alpha, r, g, b, seed)
  if puffs == MAX_PUFFS or alpha < .01 then return end
  local n = puffs + 1
  puffs = n
  X[n], Y[n], H[n], Radius[n], Alpha[n], Red[n], Green[n], Blue[n], Seed[n] = x + ox, z - h / 2 + oy, h, radius, min(1, alpha), r, g, b, seed
end

-- How strongly a fire burns, 1 to 0: it takes hold, burns, and dies down.
local function power(f, tick)
  local age = tick - f.born
  return max(0, min(1, age / 12, (f.life - age) / (f.life * .5)))
end

local COLUMN = 100        -- ticks that a puff of the column rises
local FLAME, EMBER = 15, 34
local function smoke(f, tick, count)
  if count == 0 then return end
  local age, seed, size = tick - f.born, f.seed, f.size
  local over = max(0, min(1, (f.life * 1.6 - age) / (f.life * .6)))      -- it goes on smoking after the flames
  local high = Slop(130, 220) * size ^ .5
  for i = 1, count do
    local turn = age + i * COLUMN / count
    local t = turn % COLUMN / COLUMN
    if turn % COLUMN <= age then
      local grey = .06 + .16 * t
      puff(f.x + 30 * t * t + sin(turn * .06 + seed) * 5 * t, f.z - 4, f.h + 6 + high * t, (5 + 17 * t) * size, .8 * over * (1 - t) ^ .8 * min(1, t * 8),
        grey, grey * .96, grey * .93, seed + i)
    end
  end
end
local function flames(f, tick, count, embers)
  local burns = power(f, tick)
  if burns == 0 then return end
  local age, seed, size, noise = tick - f.born, f.seed, f.size * (.45 + .55 * burns), N.noise
  local wide = f.wide * .55 * burns
  for i = 1, count do
    local turn = age + i * FLAME / count
    local t, round = turn % FLAME / FLAME, turn // FLAME
    local hot = 1 - t
    puff(f.x + (noise(seed + i, round) - .5) * wide, f.z + (noise(seed + i, round + 9000) - .5) * wide * .6, f.h + 2 + 38 * t * size,
      (9.5 - 6 * t) * size, .85 * min(1, t * 6) * hot ^ .5, 3.2, .5 + 1.5 * hot, .12 + .5 * hot * hot, seed + i * 7 + round)
  end
  for i = 1, embers do
    local turn = age + i * EMBER / embers
    local t, round = turn % EMBER / EMBER, turn // EMBER
    if noise(seed + i, round + 500) < .75 * burns then
      puff(f.x + (noise(seed - i, round) - .5) * wide + sin(turn * .3 + i) * 5 * t, f.z, f.h + 6 + 80 * t * size, 2, 1 - t, 5, 2.4 * (1 - t) + .6, .4, 1)
    end
  end
end

N.on("build2", "scorch", function()
  local tick = N.tick
  if N.stale(list, REBUILD, 1) then lay(tick) end
  if not N.stale(air, 1, 0) then return end
  left, top, right, bottom, ox, oy = N.edges()
  puffs = 0
  local n = 0
  for i = #fires, 1, -1 do
    local f = fires[i]
    if N.visible(f.x + ox, f.z + oy - f.h / 2 - 40, 110) then
      n = n + 1
      seen[n] = f
    end
  end
  if n > 0 then
    -- the more fires are in view, the fewer puffs has each
    local columns, tongues, embers = Slop(7, 12), Slop(5, 9), Slop(3, 8)
    local part = min(1, MAX_PUFFS / n / (columns + tongues + embers))
    columns, tongues, embers = max(1, floor(columns * part)), max(2, floor(tongues * part)), floor(embers * part)
    for i = 1, n do
      smoke(seen[i], tick, columns)
      flames(seen[i], tick, tongues, embers)
    end
  end
  N.size(air, puffs)
end)

N.on("draw", "scorch", function()
  local ox, oy = list.ox, list.oy
  for _, kind in ipairs {"scorch", "oil"} do
    local s = shown[kind]
    if s.n > 0 then
      list.ox, list.oy = ox, oy                                  -- each kind's list is shifted from the same place
      N.shift(list, s.n, s[1], s[2])
      local n = N.room("marks", s.n)
      if n > 0 then Paint.marks(kind, s[1], s[2], s[1], s[2], s[3], 0, s[4], n) end
    end
  end
end)

N.on("draw2", "scorch", function()
  if puffs > 0 then
    N.shift(air, puffs, X, Y)
    local n = N.room("puffs", puffs)
    if n > 0 then Paint.puffs(X, Y, H, Radius, Alpha, Red, Green, Blue, Seed, n) end
  end
  local tick = N.tick
  for i = 1, #fires do
    local f = fires[i]
    local burns = power(f, tick)
    if burns > 0 then
      local flicker = burns * (.72 + .16 * sin(tick * .9 + f.seed) + .24 * N.noise(tick // 2, f.seed))
      local x, y = N.screen(f.x, f.z, f.h + 8)
      N.light(x, y, Slop(62, 110) * f.size, 1.5 * flicker, .68 * flicker, .2 * flicker, f.h + 14)
    end
  end
end)
