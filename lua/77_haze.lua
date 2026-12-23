-- Heat haze: the air shimmers over what is hot. Places that something made hot, by an explosion or a shot, cool down where they are;
-- engines, power plants and lava stay hot.
local N = Slopify
if not Fx.hazes then return end

local MAX_SPOTS = 200     -- hot places remembered; the oldest give way
local MAX_HAZES = 256     -- in a frame; the strongest are shown
local MAX_ASKED = 420     -- considered
local LAVA = 128          -- pixels between the places of a lava sea
local FLAME = 5           -- the shot kind of flames

-- Buildings that are always hot, by the names of the game's files; nothing in their data tells them. The number is how hot.
local PLANTS = {ARMFUS = .6, CORFUS = .6, ARMCKFUS = .6, ARMGEO = .55, CORGEO = .55, CMGEOTHERMAL = .55, ARMMMKR = .45, CORMMKR = .45, ARMAFUS = .8, CORAFUS = .8}

local X, Z, H, Radius, Heat, Born, Life = {}, {}, {}, {}, {}, {}, {}
local nextSpot, spots = 0, 0
local known = {}          -- [blast] = its birth, once looked at

local function spot(x, z, h, radius, heat, life)
  local i = nextSpot % MAX_SPOTS + 1
  nextSpot = i
  if i > spots then spots = i end
  X[i], Z[i], H[i], Radius[i], Heat[i], Born[i], Life[i] = x, z, h, radius, heat, N.tick, life
end

N.on("frame", "haze", function()
  local tick = N.tick
  local least = Slop(45, 14)
  local blasts = N.blasts()
  for i = 1, #blasts do
    local b = blasts[i]
    if known[b] ~= b.born and tick - b.born >= 6 then      -- its picture has grown by then
      known[b] = b.born
      if b.size >= least and not b.splash and not b.own then      -- the drop's are its own
        local large = math.min(1, b.size / 220)
        spot(b.x, b.z, b.h, math.min(260, 22 + b.size * .75), .35 + .85 * large, 60 + 380 * large)
      end
    end
  end
  local fired, count = N.fired()
  local all = N.level >= 40
  for i = 1, count do
    local f = fired[i]
    local size = f.kind == 4 and N.calibre(f.shot.weapon) or 0
    if size > 0 then
      spot(f.x, f.z, f.h, 20 + 34 * size, .45 + .5 * size, 25 + 60 * size)
    elseif f.kind == 0 and all then
      spot(f.x, f.z, f.h, 16, .35, 14)
    end
  end
end)

-- What is hot about a type of unit: false, or {kind, how hot, how far behind its middle, radius, height}.
local kinds = {}
local function kind(type)
  local k = kinds[type]
  if k == nil then
    local d = UnitDefs[type]
    k = false
    if d then
      local plant = PLANTS[d.unitname:upper()]
      if plant then
        k = {"plant", plant, 0, math.max(30, d.modelWidth * .62), d.modelHeight * .9}
      elseif d.flying then
        k = {"jet", .75, d.modelLength * .5, math.max(14, d.modelWidth * .42), 0}
      elseif d.canHover then
        k = {"hover", .5, d.modelLength * .25, math.max(18, d.modelWidth * .8), 2}
      end
    end
    kinds[type] = k
  end
  return k
end

local list, count = {}, 0
local AX, AY, AH, AR, AS, Value = {}, {}, {}, {}, {}, {}
local left, top, right, bottom = 0, 0, 0, 0
-- For "build2", where the screen's places are those of the flat map.
local function haze(x, z, h, radius, strength)
  local y = z - h / 2
  if strength < .25 or x + radius < left or x - radius > right or y + radius < top or y - radius > bottom or count == MAX_ASKED then return end
  local n = count + 1
  count = n
  AX[n], AY[n], AH[n], AR[n], AS[n] = x, y, h, radius < 1024 and radius or 1024, strength < 32 and strength or 32
end

local lava = {}           -- [place] = {x, z, radius, strength} of the sea there, or false
local function overLava(strength)
  local sea = N.sea
  -- whole steps of the map, so that they stay where they are as the view scrolls
  for gz = (N.top + sea / 2) // LAVA, (N.top + N.height + sea / 2) // LAVA + 1 do
    for gx = N.left // LAVA, (N.left + N.width) // LAVA + 1 do
      local key = gz * 4096 + gx
      local wet = lava[key]
      if wet == nil then
        -- the middle of what of the place is under the sea, looked at in nine points
        local n, x, z = 0, 0, 0
        for k = 0, 8 do
          local px, pz = gx * LAVA + 21 + 43 * (k % 3), gz * LAVA + 21 + 43 * (k // 3)
          if px >= 0 and pz >= 0 and (N.ground(px, pz) or sea) < sea then n, x, z = n + 1, x + px, z + pz end
        end
        wet = n > 0 and {x / n, z / n, LAVA * (.35 + .05 * n), .75 + .5 * N.noise(gx // 1, gz // 1)}
        lava[key] = wet
      end
      if wet then haze(wet[1], wet[2], sea, wet[3], strength * wet[4]) end
    end
  end
end

N.on("build2", "haze", function()
  if not N.stale(list, 1, 1) then return end
  local tick, strong, wide = N.tick, Slop(4, 8), Slop(1, 1.55)
  local sin, cos = math.sin, math.cos
  count = 0
  left, top, right, bottom = N.left, N.top, N.left + N.width, N.top + N.height
  local v = N.units()
  local types, xs, ys, zs, building, moving, headings = v.type, v.x, v.y, v.z, v.building, v.moving, v.heading
  for i = 1, v.n do
    local k = kind(types[i])
    if k and not building[i] then
      local what = k[1]
      if what == "plant" then
        haze(xs[i], zs[i], ys[i] + k[5], k[4] * wide * 1.3, strong * k[2])
      elseif moving[i] or what == "hover" then
        local turn = headings[i] * 9.587379924e-5      -- 65536 to a turn, 0 to the north; the engines are behind
        haze(xs[i] + sin(turn) * k[3], zs[i] + cos(turn) * k[3], ys[i] + k[5], k[4] * wide, strong * (moving[i] and k[2] or k[2] * .5))
      end
    end
  end
  for i = 1, spots do
    local age, life = tick - Born[i], Life[i]
    if age >= 0 and age < life then
      local t = age / life
      -- hot air goes up, and spreads
      haze(X[i], Z[i], H[i] + 26 * t, Radius[i] * wide * (.8 + .4 * t), strong * Heat[i] * (1 - t) * (age < 5 and age / 5 or 1))
    end
  end
  local shots, n = N.shots()
  for i = 1, n do
    local s = shots[i]
    if s.kind == FLAME then haze(s.x, s.z, s.h + 6, 26 * wide, strong * .8) end
  end
  if not N.water and N.sea > 0 then overLava(strong * .45) end
  -- the strongest of too many
  if count > MAX_HAZES then
    for i = 1, count do Value[i] = AS[i] * AR[i] * .06 end
    local level, room = N.cut(Value, count, MAX_HAZES)
    local kept = 0
    for i = 1, count do
      local l = math.min(63, Value[i] // 1)
      if l == level then room = room - 1 end
      if l > level or l == level and room >= 0 then
        kept = kept + 1
        AX[kept], AY[kept], AH[kept], AR[kept], AS[kept] = AX[i], AY[i], AH[i], AR[i], AS[i]
      end
    end
    count = kept
  end
end)

N.on("draw2", "haze", function()
  if count == 0 then return end
  N.shift(list, count, AX, AY)
  local n = N.room("hazes", count)
  if n > 0 then Fx.hazes(AX, AY, AH, AR, AS, n) end
end)
