-- All that Total Slopification reads of the match and the map. Another name in btm's API is changed here and nowhere else.
local N = Nano

local SHOTS = {"weapon", "x", "y", "z", "kind", "startX", "startY", "startZ", "startSeen", "tick", "color"}
local EXPLOSIONS = {"id", "x", "y", "z", "frame", "size", "splash"}
local UNITS = {"id", "type", "x", "y", "z", "building"}
local SMOOTH = .85        -- how much of a boat's speed is kept each tick: positions are whole pixels, so one step says little
local JUMP = 40           -- pixels a tick: more is no travel

N.sea = select(3, Map.size())
N.water = not (Map.lava and Map.lava())      -- on a lava map the "sea" is lava

local palette = {}
function N.paletteColour(index)
  if not index or index < 0 then return 0, 0, 0 end
  local c = palette[index]
  if not c then
    c = {Draw.rgb(index)}
    palette[index] = c
  end
  return c[1], c[2], c[3]
end

-- The rows below are made once and filled anew in each frame.
local shots, shotCount = {}, nil
local explosions = {}
local boats = {}

function N.newFrame() shotCount = nil end

-- The shots in sight, and their number: {x, z, h, sx, sz, sh (the start), startSeen, kind, weapon, tick (of its making), colour}.
function N.shots()
  if not shotCount then
    local v = View.projectiles(SHOTS)
    shotCount = v.n
    for i = 1, v.n do
      local s = shots[i]
      if not s then
        s = {}
        shots[i] = s
      end
      s.x, s.z, s.h = v.x[i], v.z[i], v.y[i]
      s.sx, s.sz, s.sh = v.startX[i], v.startZ[i], v.startY[i]
      s.startSeen = v.startSeen[i]
      s.kind, s.weapon, s.tick, s.colour = v.kind[i], v.weapon[i], v.tick[i], v.color[i]
    end
  end
  return shots, shotCount
end

-- The explosions in sight, and their number: {id, x, z, h, frame, size, splash}.
function N.readExplosions()
  local v = View.explosions(EXPLOSIONS)
  for i = 1, v.n do
    local e = explosions[i]
    if not e then
      e = {}
      explosions[i] = e
    end
    e.id, e.x, e.z, e.h, e.frame, e.size = v.id[i], v.x[i], v.z[i], v.y[i], v.frame[i], v.size[i]
    e.splash = v.splash[i]
  end
  return explosions, v.n
end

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
      c = {kind = kind, length = math.max(16, d.modelLength), width = math.max(8, d.modelWidth), height = d.modelHeight}
    end
    classes[type] = c
  end
  return c
end

-- The units in sight, read once a tick: the boats, and the land units, finished ones only.
local boatRows, landRows, unitTick = {n = 0}, {n = 0}, nil
local function add(list, id, type, class, x, y, z)
  local n = list.n + 1
  list.n = n
  local u = list[n]
  if not u then
    u = {}
    list[n] = u
  end
  u.id, u.type, u.class, u.x, u.y, u.z = id, type, class, x, y, z
end
local function readUnits()
  if unitTick == N.tick then return end
  unitTick = N.tick
  local v = View.units(UNITS)
  local ids, types, xs, ys, zs, building = v.id, v.type, v.x, v.y, v.z, v.building
  boatRows.n, landRows.n = 0, 0
  for i = 1, v.n do
    local c = class(types[i])
    if c and not building[i] then add(c.kind == "boat" and boatRows or landRows, ids[i], types[i], c, xs[i], ys[i], zs[i]) end
  end
end

-- The land units, and their number: {id, type, class, x, y (height), z}.
function N.landUnits()
  readUnits()
  return landRows, landRows.n
end

-- The boats in sight, and their number: {id, x, z, top (its height), vx, vz, speed (pixels a tick), length, width}. Call it once
-- a tick at most: the speed comes from the way between two calls.
local moving = {}
function N.boats(tick)
  readUnits()
  for i = 1, boatRows.n do
    local u = boatRows[i]
    local id, c = u.id, u.class
    local m = moving[id]
    if not m then
      m = {id = id, x = u.x, z = u.z, vx = 0, vz = 0, seen = tick - 1}
      moving[id] = m
    end
    local passed = math.max(1, tick - m.seen)
    local dx, dz = (u.x - m.x) / passed, (u.z - m.z) / passed
    if m.type ~= u.type or math.abs(dx) + math.abs(dz) > JUMP then
      m.type, m.length, m.width = u.type, c.length, c.width
      m.vx, m.vz, dx, dz = 0, 0, 0, 0
    end
    local keep = SMOOTH ^ passed
    m.vx, m.vz = dx + (m.vx - dx) * keep, dz + (m.vz - dz) * keep
    m.speed = math.sqrt(m.vx * m.vx + m.vz * m.vz)
    m.x, m.z, m.top, m.seen = u.x, u.z, u.y + c.height, tick
    boats[i] = m
  end
  for i = #boats, boatRows.n + 1, -1 do boats[i] = nil end
  for id, m in pairs(moving) do
    if m.seen ~= tick then moving[id] = nil end
  end
  return boats, boatRows.n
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

-- Read before all else of a tick, so that it counts to btm's "frame" callback.
N.on("frame", "scene", function()
  N.fired()
  N.blasts()
end)
