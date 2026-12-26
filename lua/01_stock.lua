-- What a released btm doesn't tell a script, worked out from what it does: how each shot is drawn, where it was fired and by whom, where it
-- ended, who was hit and who died. A btm that has these reads (View.explosions and the rest) is asked, and this script does nothing.
--
-- All of it comes from the player's own view and from the game's files, so it knows no more than the player sees. It is a good guess and
-- no record: a shot that runs out of time bursts here too.
local N = Slopify

-- ---- the definitions, with what is missing read from the game's files

-- The files that hold many weapons. The others have one unit's each, and are looked for when its weapon is first asked for.
local WEAPON_FILES = {"weapons", "cannons", "lasers", "missiles", "rockets", "units", "meteors", "fires", "earthquake", "decoy_commander_blast"}
local WEAPON_NAMES = {"weapons/%s_weapon.tdf", "weapons/%s weapon.tdf", "weapons/%s.tdf"}
-- For a weapon in none of them: its kind by a word of its name.
local WORDS = {{"LASER", 0}, {"BEAM", 0}, {"LIGHTNING", 7}, {"FLAME", 5}, {"MISSILE", 1}, {"ROCKET", 1}, {"TORP", 1}, {"DEPTH", 6}, {"BOMB", 6}}
local SHELL = 4
local TICKS = 30          -- in a second

local function key(body, name) return body:match("[%s;{]" .. name .. "%s*=%s*([^;\r\n]*)") end
local function number(body, name) return tonumber((key(body, name) or ""):match("%-?[%d.]+") or nil) end

local written = {}        -- [weapon] = what its file says
local function readWeapons(path)
  local text = Client.file(path)
  if not text then return end
  for body in text:gsub("//[^\r\n]*", ""):lower():gmatch("%[[^%]]+%]%s*(%b{})") do
    local id = number(body, "id")
    if id and not written[id] then
      written[id] = {kind = number(body, "rendertype") or SHELL, damage = number(body, "default") or 0, colour = number(body, "color") or -1,
        startSmoke = number(body, "startsmoke") == 1, velocity = (number(body, "weaponvelocity") or 0) / TICKS, shake = number(body, "shakemagnitude") or 0,
        ballistic = number(body, "ballistic") == 1}
    end
  end
end

local carriers                  -- [weapon] = the name of a unit type that has it
local function weaponFile(id)
  if not carriers then
    carriers = {}
    for _, name in ipairs(WEAPON_FILES) do readWeapons("weapons/" .. name .. ".tdf") end
    local k = 1
    while UnitDefs[k] do
      for _, w in ipairs(UnitDefs[k].weapons) do carriers[w] = carriers[w] or UnitDefs[k].unitname:lower() end
      k = k + 1
    end
  end
  for _, form in ipairs(WEAPON_NAMES) do
    if written[id] or not carriers[id] then break end
    readWeapons(form:format(carriers[id]))
  end
  return written[id]
end

-- A list of definitions that adds to btm's own, each made once.
local function with(defs, add)
  return setmetatable({}, {__index = function(all, k)
    local d = defs[k]
    if d == nil then return nil end
    local more = setmetatable(add(d, k), {__index = d})
    rawset(all, k, more)
    return more
  end})
end

local some = WeaponDefs[1] or WeaponDefs[0]
if not (some and some.kind) then
  WeaponDefs = with(WeaponDefs, function(d, id)
    local w = weaponFile(id)
    if w then return w end
    local kind, name = SHELL, d.name:upper()
    for _, word in ipairs(WORDS) do
      if name:find(word[1], 1, true) then kind = word[2] break end
    end
    return {kind = kind, damage = d.area, colour = -1, startSmoke = false, velocity = 0, shake = 0, ballistic = kind == SHELL}
  end)
end

if UnitDefs[1] and not UnitDefs[1].modelWidth then
  UnitDefs = with(UnitDefs, function(d)
    local body = ((Client.file("units/" .. d.unitname:lower() .. ".fbi") or ""):lower())
    local wide, long = d.footprintX, d.footprintZ
    return {canHover = number(body, "canhover") == 1, floater = number(body, "floater") == 1, minWaterDepth = number(body, "minwaterdepth") or 0,
      movementClass = (key(body, "movementclass") or ""):upper(), modelWidth = 13 * wide, modelLength = 13 * long,
      modelHeight = math.floor(10 + 7 * math.min(wide, long))}
  end)
end

-- Trees and bushes are what burns and holds no metal.
if FeatureDefs[1] and not FeatureDefs[1].category then
  FeatureDefs = with(FeatureDefs, function(d) return {category = d.energy > 0 and d.metal == 0 and not d.geothermal and "trees" or ""} end)
end

-- ---- the units: which fly, how fast each is, and how far one is built

local HIGH = 12           -- pixels over the ground from which an aircraft is in the air
local places = {}         -- [unit] = {x, z, seen, speed}
function N.fillUnits(v)
  if v.speed then return end        -- btm has told
  v.flying, v.speed, v.moving, v.bank, v.built = {}, {}, {}, {}, {}
  local tick = N.tick
  for i = 1, v.n do
    local id, x, z, d = v.id[i], v.x[i], v.z[i], UnitDefs[v.type[i]]
    local p = places[id]
    if not p then
      p = {x = x, z = z, seen = tick, speed = 0}
      places[id] = p
    elseif tick > p.seen then
      p.speed = math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2) / (tick - p.seen)
      p.x, p.z, p.seen = x, z, tick
    end
    v.speed[i], v.moving[i], v.bank[i] = math.floor(p.speed * TICKS + .5), p.speed > 0, 0
    v.flying[i] = d.flying and v.y[i] > math.max(N.sea, Map.height(x, z) or 0) + HIGH
    -- the health of what is being built grows with it
    v.built[i] = not v.building[i] and 1000 or math.max(0, math.min(999, 1000 * v.health[i] // math.max(1, d.health)))
  end
  for id, p in pairs(places) do
    if p.seen ~= tick then places[id] = nil end
  end
end

local tellsBursts, tellsDeaths = View.explosions ~= nil, View.deaths ~= nil
if tellsBursts and tellsDeaths then return end

-- ---- hits and deaths, where btm tells when a unit was damaged and which picture an explosion has. A unit is gone from a place in sight, and
-- an explosion that its type dies with began there; one of the player's own shots is gone, and an enemy in sight where it ended was
-- damaged in the same ticks.

if tellsBursts and WeaponDefs[0] and WeaponDefs[0].explosionPicture then
  local CLOSE, A_TICK = 24, 16        -- pixels: how far an explosion may be from where its unit was last seen, and how much farther for each tick since
  local BESIDE = 16                   -- how far beside a unit's own size a shot may end that hit it
  local RECENT = 30                   -- ticks for which a hit counts for a unit's end
  local deaths, hits = {}, {}         -- of this tick
  local shown, own, struckAt, seenAt, lastBurst = {}, {}, {}, nil, 0

  -- The distance over the ground from a place to the way from a to b.
  local function beside(x, z, ax, az, bx, bz)
    local dx, dz = bx - ax, bz - az
    local t = math.max(0, math.min(1, ((x - ax) * dx + (z - az) * dz) / math.max(dx * dx + dz * dz, 1e-6)))
    return math.sqrt((x - ax - t * dx) ^ 2 + (z - az - t * dz) ^ 2)
  end

  -- The pictures that a unit type's two death weapons explode with, on land and on water.
  local ends = {}
  local function endsWith(type, picture)
    local list = ends[type]
    if not list then
      list = {}
      ends[type] = list
      local d = UnitDefs[type]
      for _, w in ipairs {d.explodeAs, d.selfDestructAs} do
        local weapon = w ~= 0 and WeaponDefs[w]
        if weapon then list[weapon.explosionPicture], list[weapon.waterPicture] = true, true end
      end
      list[-1] = nil
    end
    return list[picture]
  end

  local function burstsOf(passed)
    local v, began, last = View.explosions({"id", "x", "y", "z", "frame", "picture"}), {}, lastBurst
    for i = 1, v.n do
      if v.id[i] > lastBurst then
        if v.frame[i] <= passed then began[#began + 1] = {x = v.x[i], y = v.y[i], z = v.z[i], picture = v.picture[i]} end
        last = math.max(last, v.id[i])
      end
    end
    lastBurst = last
    return began
  end

  local function unitsNow()
    local v, now = N.units(), {}
    for i = 1, v.n do
      local id, health = v.id[i], v.health[i]
      now[id] = {id = id, type = v.type[i], owner = v.owner[i], x = v.x[i], y = v.y[i], z = v.z[i], enemy = not v.own[i] and not v.allied[i],
        -- none is told of a type that keeps it to itself
        hidden = health < 0, health = math.max(0, health), damaged = v.damaged and v.damaged[i] or -1}
    end
    return now
  end

  local function deathsOf(before, now, began, passed)
    local list, reach, grid, wide = {}, CLOSE + A_TICK * passed, nil, 0
    if #began == 0 then return list end
    for id, u in pairs(before) do
      if not now[id] or now[id].type ~= u.type then
        for _, b in ipairs(began) do
          if math.abs(b.x - u.x) <= reach and math.abs(b.y - u.y) <= reach and math.abs(b.z - u.z) <= reach and endsWith(u.type, b.picture) then
            if not grid then grid, wide = View.sightGrid() end
            if grid:byte((u.z - (u.y >> 1) >> 5) * wide + (u.x >> 5) + 1) == 2 then list[#list + 1] = u end
            break
          end
        end
      end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
  end

  -- The player's shots, and those of the last tick that are gone. The view gives a shot no number: it is the nearest to where it was going
  -- of those of its weapon and tick.
  local function shotsOf(tick, passed)
    local v, now, left, gone, t = View.projectiles({"weapon", "x", "y", "z", "startX", "startY", "startZ", "tick", "own"}), {}, {}, {}, math.max(1, passed)
    for i = 1, v.n do
      if v.own[i] then
        local s, age = {weapon = v.weapon[i], born = v.tick[i], x = v.x[i], y = v.y[i], z = v.z[i]}, math.max(1, tick - v.tick[i])
        s.vx, s.vy, s.vz = (s.x - v.startX[i]) / age, (s.y - v.startY[i]) / age, (s.z - v.startZ[i]) / age
        now[#now + 1] = s
        local key = s.born << 16 | s.weapon
        left[key] = left[key] or {}
        table.insert(left[key], s)
      end
    end
    for _, s in ipairs(own) do
      local list, best, least = left[s.born << 16 | s.weapon] or {}, nil, math.huge
      for k, o in ipairs(list) do
        local away = (o.x - s.x - s.vx * t) ^ 2 + (o.y - s.y - s.vy * t) ^ 2 + (o.z - s.z - s.vz * t) ^ 2
        if away < least then best, least = k, away end
      end
      if best then
        local o = list[best]
        list[best] = list[#list]
        list[#list] = nil
        o.vx, o.vy, o.vz = (o.x - s.x) / t, (o.y - s.y) / t, (o.z - s.z) / t
      else
        gone[#gone + 1] = s
      end
    end
    own = now
    return gone
  end

  local function hitsOf(before, now, gone, began, tick, passed)
    -- the units that were damaged: the timer runs down by one a tick from the last damage
    local struck = {}
    for id, was in pairs(before) do
      local u = now[id]
      if was.enemy and u and u.type == was.type then
        if u.enemy and was.damaged >= 0 and u.damaged > math.max(was.damaged - passed, 0) then
          struck[#struck + 1] = {id = id, u = u, lost = math.max(0, was.health - u.health), kill = was.health > 0 and u.health == 0 and not u.hidden, shots = {}}
        end
      elseif was.enemy then
        for _, d in ipairs(deaths) do
          if d.id == id and d.type == was.type then
            struck[#struck + 1] = {id = id, u = was, lost = was.health, kill = was.health > 0 or was.hidden, shots = {}}
          end
        end
      end
    end
    if #struck == 0 then return {} end
    table.sort(struck, function(a, b) return a.id < b.id end)
    local found = {}
    for _, s in ipairs(gone) do
      local w, t = WeaponDefs[s.weapon], math.max(1, passed)
      local ex, ez, blast, least = s.x + s.vx * t, s.z + s.vz * t, nil, 2 * BESIDE
      for _, b in ipairs(began) do
        if b.picture >= 0 and (b.picture == w.explosionPicture or b.picture == w.waterPicture) then
          local far = beside(b.x, b.z, s.x, s.z, ex, ez)
          if far < least or far == least and not blast then blast, least = b, far end
        end
      end
      -- a weapon's area is the width of its blast
      local ax, az, bx, bz, reach = s.x, s.z, ex, ez, BESIDE
      if blast then ax, az, bx, bz, reach = blast.x, blast.z, blast.x, blast.z, math.max(BESIDE, w.area / 2) end
      local nearest, nearestFar = nil, math.huge
      for _, h in ipairs(struck) do
        local d = UnitDefs[h.u.type]
        local far = beside(h.u.x, h.u.z, ax, az, bx, bz) - 8 * math.max(d.footprintX, d.footprintZ)
        if far <= reach and far < nearestFar then nearest, nearestFar = h, far end
      end
      if nearest then
        local place = blast or nearest.u
        local f = {of = nearest, nth = #nearest.shots, weapon = s.weapon, x = place.x, y = place.y, z = place.z}
        table.insert(nearest.shots, f)
        found[#found + 1] = f
      end
    end
    local list = {}
    for _, f in ipairs(found) do
      local h, n = f.of, #f.of.shots
      list[#list + 1] = {x = f.x, y = f.y, z = f.z, target = h.id, type = h.u.type, weapon = f.weapon, damage = h.lost // n + (f.nth < h.lost % n and 1 or 0),
        kill = h.kill and f.nth == n - 1}
      struckAt[h.id] = {type = h.u.type, tick = tick}
    end
    return list
  end

  local function look()
    local tick = N.tick
    if seenAt == tick then return end
    local passed = seenAt and math.max(0, tick - seenAt) or 0
    seenAt = tick
    local began, now = burstsOf(passed), unitsNow()
    local before = shown
    shown = now
    deaths = deathsOf(before, now, began, passed)
    hits = hitsOf(before, now, shotsOf(tick, passed), began, tick, passed)
    for id, s in pairs(struckAt) do
      if tick - s.tick > RECENT or tick < s.tick then struckAt[id] = nil end
    end
    for _, d in ipairs(deaths) do
      local s = struckAt[d.id]
      d.byMe = s ~= nil and s.type == d.type
    end
  end
  function N.deaths() look() return deaths end
  function N.hits() look() return hits end
  return
end

-- ---- the units, by the weapons they have

local NEAR = 44           -- pixels: how far from its unit's middle a shot may come out, at least
local GONE = 6            -- ticks for which a unit's end, a burst and a kill belong together
local WEAK = .5           -- the part of its health below which a unit that is gone has died, also with no burst near it
local AROUND = 60         -- pixels around a unit's middle in which a burst can have been its end, or a shot have hit it

local armed, armedTick = {}, nil        -- [weapon] = the rows of N.units() that have it
local function shooter(weapon, x, z, reach)
  local v = N.units()
  if armedTick ~= N.tick then
    armedTick = N.tick
    for w in pairs(armed) do armed[w] = nil end
    for i = 1, v.n do
      if not v.building[i] then
        for _, w in ipairs(UnitDefs[v.type[i]].weapons) do
          local list = armed[w]
          if not list then
            list = {}
            armed[w] = list
          end
          list[#list + 1] = i
        end
      end
    end
  end
  local best, least = nil, reach * reach
  for _, i in ipairs(armed[weapon] or {}) do
    local dx, dz = v.x[i] - x, v.z[i] - z
    local far = dx * dx + dz * dz
    if far < least then best, least = i, far end
  end
  return best and v, best
end

-- ---- shots: btm gives a weapon and a place, and here each gets a number that lasts

local LOOK = 24           -- shots of the last tick looked at for the one a row goes on from
local MAX_ASKED = 40      -- new shots a tick whose shooter is looked for

local flying = {}         -- [weapon] = the shots seen in the last tick, in the view's order
local shots, count, shotTick = {}, 0, nil
local bursts, lastBurst = {}, 0         -- the explosions that show: {id, x, y, z, size, splash, born}
local ended = {}          -- the shots that ended in this tick

local function burst(x, y, z, size)
  local ground = Map.height(x // 1 | 0, z // 1 | 0)
  lastBurst = lastBurst + 1
  bursts[#bursts + 1] = {id = lastBurst, x = x // 1 | 0, y = y // 1 | 0, z = z // 1 | 0, size = size // 1 | 0, born = N.tick,
    splash = ground ~= nil and ground < N.sea and y <= N.sea + 6}
end

local COLUMNS = {"weapon", "x", "y", "z"}
local function follow()
  if shotTick == N.tick then return end
  local steps = math.max(1, N.steps)
  local v, abs = View.projectiles(COLUMNS), math.abs
  local before, asked = flying, 0
  for i = #bursts, 1, -1 do
    local age = N.tick - bursts[i].born
    if age < 0 or age > 10 + bursts[i].size * .12 then table.remove(bursts, i) end
  end
  flying, shotTick, count = {}, N.tick, v.n
  for i = #ended, 1, -1 do ended[i] = nil end
  for i = #shots, v.n + 1, -1 do shots[i] = nil end
  for i = 1, v.n do
    local weapon, x, h, z = v.weapon[i], v.x[i], v.y[i], v.z[i]
    local d = WeaponDefs[weapon]
    local old, s = before[weapon], nil
    local reach = 16 + ((d and d.velocity or 0) + 4) * steps * 1.3
    -- the view keeps its order, so the first one not taken yet is nearly always the one
    if old then
      local from = old.at or 1
      for k = from, math.min(#old, from + LOOK) do
        local o = old[k]
        if o and abs(o.x + o.vx * steps - x) < reach and abs(o.z + o.vz * steps - z) < reach then
          s, old[k] = o, false
          break
        end
      end
      while old[old.at or 1] == false do old.at = (old.at or 1) + 1 end
    end
    if s then
      s.vx, s.vz, s.vh = (x - s.x) / steps, (z - s.z) / steps, (h - s.h) / steps
    else
      s = {weapon = weapon, kind = d and d.kind or SHELL, colour = d and d.colour or -1, tick = N.tick, vx = 0, vz = 0, vh = 0, sx = x, sz = z, sh = h,
        own = false, startSeen = false}
      if asked < MAX_ASKED then
        asked = asked + 1
        local u, k = shooter(weapon, x, z, NEAR + reach)
        if u then
          s.sx, s.sz, s.sh = u.x[k], u.z[k], u.y[k] + UnitDefs[u.type[k]].modelHeight * .6
          s.own, s.startSeen = u.own[k], true
        end
      end
    end
    s.x, s.z, s.h = x, z, h
    shots[i] = s
    local list = flying[weapon]
    if not list then
      list = {}
      flying[weapon] = list
    end
    list[#list + 1] = s
  end
  -- those that are gone have hit something, when the place is in sight
  for weapon, list in pairs(before) do
    local d = WeaponDefs[weapon]
    for _, s in ipairs(list) do
      if s then
        local x, z = s.x + s.vx * .5, s.z + s.vz * .5
        if View.sight(x // 1 | 0, z // 1 | 0) == 2 then
          s.x, s.z, s.h = x, z, s.h + s.vh * .5
          ended[#ended + 1] = s
          burst(x, s.h, z, math.max(16, math.min(420, 14 + (d and d.area or 16) * .9)))
        end
      end
    end
  end
end

if not tellsBursts then
  function N.shots()
    follow()
    return shots, count
  end
end

-- ---- hits and deaths, from the units' health and the player's own kills

local units, kills = {}, {}             -- [unit] = its row of the last tick; and [own unit] = its kills
local deaths, hits, endTick = {}, {}, nil
local killedAt, killsLeft = -1000, 0    -- when one of the player's units last had a kill more, and how many

local function near(list, x, z, r)
  for _, b in ipairs(list) do
    if math.abs(b.x - x) < r and math.abs(b.z - z) < r then return b end
  end
end

local function ends()
  if endTick == N.tick then return end
  endTick = N.tick
  follow()
  local v, tick, now = N.units(), N.tick, {}
  deaths, hits = {}, {}
  if tick - killedAt > GONE then killsLeft = 0 end
  for i = 1, v.n do
    local id = v.id[i]
    local old = units[id]
    local u = old and old.type == v.type[i] and old or {id = id, type = v.type[i], owner = v.owner[i]}
    now[id] = u
    local health = v.health[i]
    if v.own[i] and v.kills then
      if kills[id] and v.kills[i] > kills[id] then killedAt, killsLeft = tick, killsLeft + v.kills[i] - kills[id] end
      kills[id] = v.kills[i]
    end
    u.struck = nil
    if u.health and health >= 0 and health < u.health and not v.allied[i] and not v.own[i] and not v.building[i] then
      local r = AROUND * .5 + u.wide
      for _, s in ipairs(ended) do
        if s.own and math.abs(s.x - v.x[i]) < r and math.abs(s.z - v.z[i]) < r then
          hits[#hits + 1] = {x = s.x // 1 | 0, y = s.h // 1 | 0, z = s.z // 1 | 0, target = id, type = u.type, weapon = s.weapon, damage = u.health - health, kill = false}
          break
        end
      end
    end
    u.x, u.y, u.z, u.health, u.own, u.allied, u.building = v.x[i], v.y[i], v.z[i], health, v.own[i], v.allied[i], v.building[i]
    if not u.wide then u.wide, u.most = 8 * math.max(UnitDefs[u.type].footprintX, UnitDefs[u.type].footprintZ), UnitDefs[u.type].health end
  end
  for id, u in pairs(units) do
    if not now[id] then
      kills[id] = nil
      if N.steps > 0 and View.sight(u.x, u.z) == 2 and not u.building
        and (u.health < u.most * WEAK and u.health >= 0 or near(bursts, u.x, u.z, AROUND + u.wide)) then
        local enemy = not u.own and not u.allied
        local mine = enemy and killsLeft > 0
        if mine then
          killsLeft = killsLeft - 1
          local s = near(ended, u.x, u.z, AROUND + u.wide)
          if s and s.own then
            hits[#hits + 1] = {x = s.x // 1 | 0, y = s.h // 1 | 0, z = s.z // 1 | 0, target = id, type = u.type, weapon = s.weapon, damage = math.max(1, u.health), kill = true}
          end
        end
        deaths[#deaths + 1] = {id = id, type = u.type, owner = u.owner, x = u.x, y = u.y, z = u.z, byMe = mine}
        burst(u.x, u.y + 6, u.z, 40 + u.wide * 2.2)
      end
    end
  end
  units = now
end

if not tellsDeaths then
  function N.deaths() ends() return deaths end
  function N.hits() ends() return hits end
end
if tellsBursts then return end

-- As btm's columns: v.n, and v.id[i] and so on. A burst shows for longer the larger it is, two ticks a picture.
local shown = {n = 0, id = {}, x = {}, y = {}, z = {}, frame = {}, size = {}, splash = {}}
function N.explosions()
  ends()
  local n = 0
  for i = 1, #bursts do
    local b = bursts[i]
    n = n + 1
    shown.id[n], shown.x[n], shown.y[n], shown.z[n] = b.id, b.x, b.y, b.z
    shown.frame[n], shown.size[n], shown.splash[n] = (N.tick - b.born) // 2, b.size, b.splash
  end
  shown.n = n
  return shown
end
