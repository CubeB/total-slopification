-- All that Total Slopification reads of the match and the map. Another name in btm's API is changed here and nowhere else.
local N = Slopify

local SHOTS = {"weapon", "x", "y", "z", "kind", "startX", "startY", "startZ", "startSeen", "tick", "color"}
local SHOTS_NEW = {"own"}            -- columns that not every btm has
local EXPLOSIONS = {"id", "x", "y", "z", "frame", "size", "splash"}
if Look then EXPLOSIONS[8] = "picture" end      -- a btm that has looks has this column
local UNITS = {"id", "type", "owner", "x", "y", "z", "heading", "health", "own", "allied", "building"}
local UNITS_NEW = {"kills", "bank", "moving", "flying", "speed", "built", "damaged"}
local SMOOTH = .85        -- how much of a boat's speed is kept each tick: positions are whole pixels, so one step says little
local JUMP = 40           -- pixels a tick: more is no travel

N.sea = select(3, Map.size())

-- Reads columns of a view, and those of `new` too where btm has them.
local known = {}
local function read(view, columns, new)
  if not known[view] then
    known[view] = {table.unpack(columns)}
    for _, column in ipairs(new) do
      if pcall(View[view], {column}) then table.insert(known[view], column) end
    end
  end
  return View[view](known[view])
end
N.water = not (Map.lava and Map.lava())      -- on a lava map the "sea" is lava

-- The palette, from btm or else from the game's own file.
local palette, bytes = {}, not Draw.rgb and Client.file("palettes/palette.pal") or nil
function N.paletteColour(index)
  if not index or index < 0 then return 0, 0, 0 end
  local c = palette[index]
  if not c then
    if Draw.rgb then
      c = {Draw.rgb(index)}
    elseif bytes and #bytes >= index * 4 + 3 then
      local r, g, b = bytes:byte(index * 4 + 1, index * 4 + 3)
      c = {r / 255, g / 255, b / 255}
    else
      c = {index / 255, index / 255, index / 255}
    end
    palette[index] = c
  end
  return c[1], c[2], c[3]
end

-- The palette's index that looks nearest to a colour: of the same hue first, as a brown that turns purple is worse than one too dark. About
-- 4000 instructions, so not for each thing in a frame. It gives none below FIRST, which the painter's patterns use for themselves.
local FIRST = 3
local R, G, B = {}, {}, {}
function N.nearestColour(r, g, b)
  if not R[FIRST] then
    for i = FIRST, 255 do R[i], G[i], B[i] = N.paletteColour(i) end
  end
  local least, best = 99, FIRST
  for i = FIRST, 255 do
    local x, y, z = R[i] - r, G[i] - g, B[i] - b
    local u, v = x - y, y - z
    local far = x * x + y * y + z * z + 2 * (u * u + v * v)
    if far < least then least, best = far, i end
  end
  return best
end

-- The rows below are made once and filled anew in each frame.
local shots, shotCount = {}, nil
local boats = {}

function N.newFrame() shotCount = nil end

-- The shots in sight, and their number: {x, z, h, sx, sz, sh (the start), startSeen, kind, weapon, tick (of its making), colour, own}.
function N.shots()
  if not shotCount then
    local v = read("projectiles", SHOTS, SHOTS_NEW)
    shotCount = v.n
    local x, z, h, sx, sz, sh, seen = v.x, v.z, v.y, v.startX, v.startZ, v.startY, v.startSeen
    local own, kind, weapon, tick, colour = v.own or {}, v.kind, v.weapon, v.tick, v.color
    for i = 1, v.n do
      local s = shots[i]
      if not s then
        s = {}
        shots[i] = s
      end
      s.x, s.z, s.h, s.sx, s.sz, s.sh, s.startSeen = x[i], z[i], h[i], sx[i], sz[i], sh[i], seen[i]
      s.own, s.kind, s.weapon, s.tick, s.colour = own[i] or false, kind[i], weapon[i], tick[i], colour[i]
    end
  end
  return shots, shotCount
end

-- The explosions in sight, as btm's columns: v.n, and v.id[i] and so on for each name of EXPLOSIONS (v.y is the height).
function N.explosions() return View.explosions(EXPLOSIONS) end

-- The unit types that go on wheels, by the names of the game's files: nothing in its data tells them from treads.
local WHEELED = {ARMFAV = true, CORFAV = true, ARMMLV = true, CORMLV = true, CORMIST = true}
-- The decoy commanders, which have none of the words of those that walk.
local WALKING = {ARMDECOM = true, CORDECOM = true}

-- What a unit type leaves behind it, as {kind, length, width, height}: "boat" (ships float, submarines need deep water), "foot",
-- "tread" or "wheel"; false for one that leaves nothing.
local classes = {}
local function class(type)
  local c = classes[type]
  if c == nil then
    local d = UnitDefs[type]
    c = false
    if d and d.mobile and not d.flying and not d.canHover then
      local words, name = d.categories, d.unitname:upper()
      local kind = "tread"
      if d.floater or d.minWaterDepth > 0 or words.SHIP or words.UNDERWATER then
        kind = "boat"
      -- a kbot's movement class is often that of a tank, but a spider's is its own
      elseif words.KBOT or words.COMMANDER or WALKING[name] or d.movementClass:upper():find("^SPID") then
        kind = "foot"
      elseif WHEELED[name] then
        kind = "wheel"
      end
      c = {kind = kind, commander = words.COMMANDER or false, length = math.max(16, d.modelLength), width = math.max(8, d.modelWidth), height = d.modelHeight}
    end
    classes[type] = c
  end
  return c
end

-- The units in sight, read once a tick.
local unitTick, unitView = nil, {n = 0}
local function readUnits()
  if unitTick == N.tick then return end
  unitTick = N.tick
  unitView = read("units", UNITS, UNITS_NEW)
  if N.fillUnits then N.fillUnits(unitView) end      -- 01_stock.lua: what btm hasn't got
end

-- All units in sight, unfinished ones and aircraft too, as btm's columns: v.n, and v.x[i] and so on for each name of UNITS (v.y is
-- the height). Of one that the player may not look into, btm gives no true health.
function N.units()
  readUnits()
  return unitView
end

-- The finished units in the air, and their number: {id, type, x, y (height), z, heading, bank, health, speed, class = {width, length,
-- health (at most)}}. None on a btm that doesn't tell which fly.
local planes, planeCount, planeTick, flyers = {}, 0, nil, {}
function N.planes()
  if planeTick == N.tick then return planes, planeCount end
  planeTick, planeCount = N.tick, 0
  local v = N.units()
  for i = 1, v.flying and v.n or 0 do
    if v.flying[i] and not v.building[i] then
      local type, p = v.type[i], planes[planeCount + 1] or {}
      local d = UnitDefs[type]
      flyers[type] = flyers[type] or {width = math.max(8, d.modelWidth), length = math.max(8, d.modelLength), health = d.health}
      planeCount = planeCount + 1
      planes[planeCount] = p
      p.id, p.type, p.x, p.y, p.z, p.class = v.id[i], type, v.x[i], v.y[i], v.z[i], flyers[type]
      p.heading, p.bank, p.health, p.speed = v.heading[i], v.bank[i], v.health[i], v.speed and v.speed[i] or 0
    end
  end
  return planes, planeCount
end

-- What a unit type leaves behind it, as above.
N.class = class

-- The finished land units, and their number: {id, type, class, x, y (height), z}.
local landRows, landCount, landTick = {}, 0, nil
function N.landUnits()
  if landTick == N.tick then return landRows, landCount end
  landTick, landCount = N.tick, 0
  local v = N.units()
  for i = 1, v.n do
    local c = class(v.type[i])
    if c and c.kind ~= "boat" and not v.building[i] then
      landCount = landCount + 1
      local u = landRows[landCount] or {}
      landRows[landCount] = u
      u.id, u.type, u.class, u.x, u.y, u.z = v.id[i], v.type[i], c, v.x[i], v.y[i], v.z[i]
    end
  end
  return landRows, landCount
end

-- The boats in sight, and their number: {id, x, z, top (its height), vx, vz, speed (pixels a tick), length, width}. Call it once
-- a tick at most: the speed comes from the way between two calls.
local moving = {}
function N.boats(tick)
  local v, n = N.units(), 0
  local ids, types, xs, ys, zs, building = v.id, v.type, v.x, v.y, v.z, v.building
  for i = 1, v.n do
    local type = types[i]
    local c = classes[type]
    if c == nil then c = class(type) end
    if c and c.kind == "boat" and not building[i] then
      local id, x, z = ids[i], xs[i], zs[i]
      local m = moving[id]
      if not m then
        m = {id = id, x = x, z = z, vx = 0, vz = 0, seen = tick - 1}
        moving[id] = m
      end
      local passed = math.max(1, tick - m.seen)
      local dx, dz = (x - m.x) / passed, (z - m.z) / passed
      if m.type ~= type or math.abs(dx) + math.abs(dz) > JUMP then
        m.type, m.length, m.width = type, c.length, c.width
        m.vx, m.vz, dx, dz = 0, 0, 0, 0
      end
      local keep = SMOOTH ^ passed
      m.vx, m.vz = dx + (m.vx - dx) * keep, dz + (m.vz - dz) * keep
      m.speed = math.sqrt(m.vx * m.vx + m.vz * m.vz)
      m.x, m.z, m.top, m.seen = x, z, ys[i] + c.height, tick
      n = n + 1
      boats[n] = m
    end
  end
  for i = #boats, n + 1, -1 do boats[i] = nil end
  for id, m in pairs(moving) do
    if m.seen ~= tick then moving[id] = nil end
  end
  return boats, n
end

-- The players' colours, by the view's number of the colour: {r, g, b}, not to be changed.
local TEAM = {[0] = {.2, .3, .95}, {.9, .12, .1}, {.9, .9, .9}, {.15, .75, .2}, {.1, .15, .55}, {.6, .2, .8}, {.95, .85, .15}, {.12, .12, .12},
  {.4, .65, 1}, {.8, .65, .45}}
local teams = {}          -- by player
function N.teamColour(owner)
  local c = teams[owner]
  if not c then
    local v = View.players({"index", "color"})
    for i = 1, v.n do teams[v.index[i]] = TEAM[v.color[i]] or TEAM[0] end
    c = teams[owner] or TEAM[0]
    teams[owner] = c
  end
  return c
end

-- The height of the ground, for a place on the map.
function N.ground(x, z) return Map.height(x, z) end

-- How large a gun a weapon is, from 0 (not one that smokes) to 1 (a Bertha): shells by their damage. A tank's do about 110, a
-- battleship's 260, a Bertha's 2000. Shells without startSmoke are the blasts of dying units.
local SHELL, SMALLEST = 4, 80
local calibres = {}
function N.calibre(weapon)
  local c = calibres[weapon]
  if not c then
    local d = WeaponDefs[weapon]
    c = d and d.kind == SHELL and d.startSmoke and d.damage >= SMALLEST and math.min(1, .3 + .22 * math.log(d.damage / SMALLEST)) or 0
    calibres[weapon] = c
  end
  return c
end

-- What btm gives once: the rows of a read of the tick, the same for all who ask in it, or none where btm hasn't got the view. For
-- "frame" only. The first call starts btm's watch.
local function once(view, columns, new)
  local rows, readAt = {}, nil
  return function()
    if not View[view] or readAt == N.tick then return rows end
    readAt = N.tick
    local v = read(view, columns, new)
    for i = #rows, 1, -1 do rows[i] = nil end
    for i = 1, v.n do
      local row = {}
      for _, column in ipairs(known[view]) do row[column] = v[column][i] end
      rows[i] = row
    end
    return rows
  end
end

-- The units that the player just saw blow up: an array of {id, type, owner, x, y, z, byMe}, y the height. byMe: one of the player's shots
-- hit it shortly before.
N.deaths = once("deaths", {"id", "type", "owner", "x", "y", "z"}, {"byMe"})

-- The player's own shots that just hit an enemy: an array of {x, y, z, target, type, weapon, damage, kill}.
N.hits = once("hits", {"x", "y", "z", "target", "type", "weapon", "damage", "kill"}, {})

-- The trees around a place: an array of {cx, cz (the cell), x, z, h, type, far (from the place)}.
local FEATURES = {"type", "cx", "cz", "x", "y", "z"}
local isTree = {}
local function tree(type)
  local t = isTree[type]
  if t == nil then
    local d = FeatureDefs[type]
    t = d ~= nil and d.category == "trees"
    isTree[type] = t
  end
  return t
end
local features, featuresTick
-- With `old`, those of up to so many ticks ago will do: btm gives all of the map's features each time.
function N.trees(x, z, radius, old)
  if not features or N.tick - featuresTick > (old or 0) or N.tick < featuresTick then features, featuresTick = View.features(FEATURES), N.tick end
  local v = features
  local types, xs, zs, found = v.type, v.x, v.z, {}
  for i = 1, v.n do
    local dx, dz = xs[i] - x, zs[i] - z
    if dx < radius and dx > -radius and dz < radius and dz > -radius and tree(types[i]) then
      local far = math.sqrt(dx * dx + dz * dz)
      if far < radius then
        found[#found + 1] = {cx = v.cx[i], cz = v.cz[i], x = xs[i], z = zs[i], h = v.y[i], type = types[i], far = far}
      end
    end
  end
  return found
end

-- The type of what stands in each of the map's cells of which `wanted` has the key, cx << 16 | cz.
function N.standing(wanted)
  local v, found = View.features({"type", "cx", "cz"}), {}
  local types, xs, zs = v.type, v.cx, v.cz
  for i = 1, v.n do
    local key = xs[i] << 16 | zs[i]
    if wanted[key] then found[key] = types[i] end
  end
  return found
end

-- Whether the match has just begun, and wasn't loaded.
N.fresh = Client.startTick <= 1

-- Read before all else of a tick, so that it counts to btm's "frame" callback.
N.on("frame", "scene", function()
  N.fired()
  N.blasts()
  N.deaths()
  N.hits()
end)
