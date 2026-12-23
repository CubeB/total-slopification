-- Shell casings: cannons and machine guns throw out brass, which tumbles, bounces, glints and lies about in heaps.
--
-- The casings are a ring of their own, the oldest giving way. Their way is a row of leaps, as that of the shards in 68_debris.lua, and
-- one that lies costs nothing but its drawing. They are drawn as cartridge cases by Fx.cases, and as plates by a btm without it.
if not Fx.shards then return end
local N = Slopify

local MAX_CASINGS = 475
local MOST_A_TICK = 30    -- thrown in one tick
local FEW = 4             -- and a tick, when the ring is full: else a huge battle's would be gone at once
local MAX_PUFFS = 40
local SHELL = 4           -- the kind of shot that has a casing; lasers, missiles, flames, bombs and lightning have none
local GRAVITY = .2        -- pixels a tick, each tick
local BOUNCE, SLIDE, BOUNCES = .42, .6, 3
local SMOKES = 26         -- ticks
local SINKS = 60          -- ticks in which an old one sinks away
local LEAVING = 60        -- so many of the oldest are sinking when the ring is full
local HEAP = 5            -- pixels: casings that lie in one square of this size lie on each other
local HIGHEST = 7         -- pixels of a heap
local LIE = 6             -- ticks between two looks for those that lie in view
-- A cartridge case is about as wide as the barrel it came out of, in pixels. As drawn, a machine gun's barrel is 2 to 2.5 wide, a tank's 2.5 and
-- most of the heavy guns' 3; and it is so many times as long as it is wide, a machine gun's and a heavy gun's.
local NARROW, WIDE = 2.1, 3.2
local SHORT, LONG = 2.6, 3.6
local WAIT = 2            -- ticks a shot has to show which way it flies

local X, Z, H, VX, VZ, VH, Born, Life, Size, Rest = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local Red, Green, Blue, Seed, Left, Turn, Spin, Heap, Wide = {}, {}, {}, {}, {}, {}, {}, {}, {}
local Since, Next, Ground = {}, {}, {}      -- when its leap began, and the tick of the next look at the ground: false for one that lies or is gone
local count, last, credit = 0, 0, 0
local heaps = {}
local noise, floor, min, max = N.noise, math.floor, math.min, math.max

local function rnd(from, to) return from + (to - from) * math.random() end

-- The size of a weapon's casing in pixels, 0 for none. A machine gun's shot does about 10 damage, a tank's 110 and a Bertha's 2000.
-- Shells without startSmoke are the blasts of dying units.
local sizes, wides = {}, {}
local function casing(weapon)
  local s = sizes[weapon]
  if not s then
    local d = WeaponDefs[weapon]
    s = d and d.kind == SHELL and d.startSmoke and min(14, 3 * (math.max(1, d.damage) / 12) ^ .3) or 0
    if s > 0 then s = math.max(2.6, s) end
    sizes[weapon] = s
    if d then wides[weapon] = max(NARROW, min(WIDE, 2.4 * (max(1, d.damage) / 60) ^ .15)) end
  end
  return s
end

local function gone(i)
  local h = Heap[i]
  if h then
    local n = heaps[h] - 1
    heaps[h] = n > 0 and n or nil
    Heap[i] = false
  end
  Life[i], Next[i] = 0, false
end

-- Says when to look at the ground again: on the way down in every third tick, and as soon as it is as low as at the last look.
local function plan(i, n)
  local h, vh, since, ground = H[i], VH[i], Since[i], max(Ground[i] + 1, N.sea)
  local at = n + -(i + since + n) % 3
  while n < at and h + n * (vh - GRAVITY / 2 * (n - 1)) > ground do n = n + 1 end
  Next[i] = since + n
end

-- Throws one out of a gun whose shot flies along dx, dz (0, 0 when that isn't known).
local function eject(x, z, h, dx, dz, size, wide)
  local i = last % MAX_CASINGS + 1
  last = i
  if i > count then count = i else gone(i) end
  if dx == 0 and dz == 0 then
    local turn = rnd(0, 2 * math.pi)
    dx, dz = math.cos(turn), math.sin(turn)
  end
  local side, back = rnd(.7, 1.7) + size * .06, rnd(0, .6)
  local breech = 3 + size                                      -- behind the muzzle
  local much = rnd(.92, 1.08)
  size = size * Slop(1, 1.9) * much
  Wide[i] = wide * Slop(1, 1.1) * much
  local shade = rnd(.86, 1)
  X[i], Z[i], H[i] = x - dx * breech, z - dz * breech, h
  VX[i], VZ[i], VH[i] = -dz * side - dx * back, dx * side - dz * back, rnd(1.5, 2.6) * Slop(1, 1.35)
  Born[i], Life[i], Size[i], Rest[i] = N.tick, floor(rnd(.7, 1.2) * Slop(1200, 5400)), size, false
  Red[i], Green[i], Blue[i] = shade, .7 * shade, .2 * shade    -- never changed: btm shapes a shard by its size and colour
  Seed[i], Left[i], Turn[i], Spin[i], Heap[i] = math.random(1, 60000), BOUNCES, rnd(0, 6), rnd(.35, .8), false
  Since[i], Ground[i] = N.tick, N.ground(X[i] // 1, Z[i] // 1) or 0
  plan(i, VH[i] // GRAVITY + 1 | 0)
end

local function look(i)
  local at = Next[i]
  local n = at - Since[i]
  local x, z, h, vh = X[i] + VX[i] * n, Z[i] + VZ[i] * n, H[i] + n * (VH[i] - GRAVITY / 2 * (n - 1)), VH[i] - GRAVITY * n
  local ground = N.ground(x // 1, z // 1) or 0
  Ground[i] = ground
  if ground < N.sea and h <= N.sea then
    if N.water then N.dust(x, z, N.sea, 0, 0, .45, .1, 1.5, 3 + Size[i] * .7, .55, 13, .88, .94, 1) end
    gone(i)
  elseif h > ground + 1 then
    plan(i, n + 1)
  else
    h = ground + 1
    Turn[i], Since[i] = Turn[i] + Spin[i] * n, at
    if Left[i] > 0 and vh < -.7 then
      vh, VX[i], VZ[i], Left[i], Spin[i] = -vh * BOUNCE, VX[i] * SLIDE + rnd(-.2, .2), VZ[i] * SLIDE + rnd(-.2, .2), Left[i] - 1, Spin[i] * .7
      X[i], Z[i], H[i], VH[i] = x, z, h, vh
      plan(i, vh // GRAVITY + 1 | 0)
    else
      local heap = (x // HEAP) << 20 | z // HEAP
      local under = heaps[heap] or 0
      heaps[heap], Heap[i], Rest[i], Next[i] = under + 1, heap, at, false
      X[i], Z[i], H[i] = x, z, h + min(HIGHEST, under * Size[i] * .12)
    end
  end
end

-- The shots of this tick, and those that didn't show yet which way they fly.
local waiting, found = {}, {}
local function key(tick, weapon, x, z) return (tick << 40 ~ weapon << 32) + z * 65536 + x end

local function throw(f, dx, dz)
  local d = math.sqrt(dx * dx + dz * dz)
  if d > 0 then dx, dz = dx / d, dz / d end
  for _ = 1, f.many do eject(f.x, f.z, f.h, dx, dz, f.size, f.wide) end
end

local function collect(tick)
  local fired, n = N.fired()
  -- the place that will be needed in two ticks or so: is it free?
  local ahead = (last + 2 * MOST_A_TICK) % MAX_CASINGS + 1
  credit = min(MOST_A_TICK, credit + (ahead <= count and tick - Born[ahead] < Life[ahead] and FEW or MOST_A_TICK))
  local more, all = Slop(1, 3.4), 0
  for i = 1, n do
    local f = fired[i]
    local size = f.kind == SHELL and casing(f.shot.weapon) or 0
    if size > 0 and all < credit then
      local s = f.shot
      local many = min(credit - all, floor(more + noise(s.sx + s.sz, tick)))
      all = all + many
      local w = {x = f.x, z = f.z, h = f.h, size = size, wide = wides[f.shot.weapon], many = many, born = tick, key = key(s.tick, s.weapon, s.sx, s.sz)}
      local dx, dz = s.x - s.sx, s.z - s.sz
      if dx * dx + dz * dz > 9 then throw(w, dx, dz) else waiting[#waiting + 1] = w end
    end
  end
  credit = credit - all
  if #waiting == 0 then return end
  for k in pairs(found) do found[k] = nil end
  local shots, seen = N.shots()
  for i = 1, seen do
    local s = shots[i]
    if tick - s.tick < 20 then found[key(s.tick, s.weapon, s.sx, s.sz)] = s end
  end
  for i = #waiting, 1, -1 do
    local w = waiting[i]
    local s = found[w.key]
    local dx, dz = s and s.x - s.sx or 0, s and s.z - s.sz or 0
    local known = dx * dx + dz * dz > 9
    if known or tick - w.born >= WAIT then
      if not known then dx, dz = 0, 0 end
      throw(w, dx, dz)
      table.remove(waiting, i)
    end
  end
end

N.on("frame", "casings", function()
  local tick = N.tick
  if not N.dropping then collect(tick) end
  for i = 1, count do
    while Next[i] and Next[i] <= tick do look(i) end
  end
end)

-- ---- the frame's lists: of those that lie, made now and then, and of those that fly or have come to lie since

local function columns() return {n = 0, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}} end      -- as Fx.shards takes them
local lying, flying = columns(), columns()
local laid = -1           -- the tick of the list of those that lie

-- Of a plate the last is its heat, of a case how thick it is.
local function add_case(l, i, x, y, h, a2, a3, bright)
  local n = l.n + 1
  local wide = Wide[i]
  local long = SHORT + (LONG - SHORT) * min(1, max(0, (wide - NARROW) / .5))
  l.n = n
  l[1][n], l[2][n], l[3][n], l[4][n], l[5][n], l[6][n], l[7][n] = x, y, h, wide * long, 0, a2, a3
  l[8][n], l[9][n], l[10][n], l[11][n] = Red[i] * bright, Green[i] * bright, Blue[i] * bright, 1 / long
end

local function add(l, i, x, y, h, a1, a2, a3, heat)
  local n = l.n + 1
  l.n = n
  l[1][n], l[2][n], l[3][n], l[4][n], l[5][n], l[6][n], l[7][n] = x, y, h, Size[i], a1, a2, a3
  l[8][n], l[9][n], l[10][n], l[11][n] = Red[i], Green[i], Blue[i], heat
end

local function lay(l, i, x, y, tick, full)
  local stays = min(1, (Life[i] - tick + Born[i]) / SINKS)
  if full then stays = min(stays, ((i - last - 1) % MAX_CASINGS) / LEAVING) end
  if stays <= 0 then return end
  local h, size, seed = H[i], Size[i], Seed[i]
  if stays < 1 then
    y = y + (1 - stays) * size * .5
    h = h - (1 - stays) * size
  end
  if Fx.cases then return add_case(l, i, x, y, h, seed, seed % 5 * .08 - .16, noise(seed, tick // LIE) > .985 and 1.8 or 1) end
  -- on its side, so that the plate looks long and narrow; one glints now and then
  add(l, i, x, y, h, seed % 7 * .06 + .95, seed, seed % 5 * .08 - .16, noise(seed, tick // LIE) > .985 and .9 or 0)
end

local air, PX, PY, PH, PR, PA, PSeed = {n = 0}, {}, {}, {}, {}, {}, {}

N.on("build2", "casings", function()
  local tick, left, top, right, bottom, ox, oy = N.tick, N.edges()
  local full = count == MAX_CASINGS
  if N.stale(lying, LIE, 1) then
    lying.n, laid = 0, tick
    for i = 1, count do
      if Rest[i] and Life[i] > 0 then
        local x, y = X[i] + ox, Z[i] - H[i] / 2 + oy
        if x > left and x < right and y > top and y < bottom then lay(lying, i, x, y, tick, full) end
      end
    end
    flying.tick = nil                                            -- or one would be in both
  end
  if not N.stale(flying, 1, 1) then return end
  N.stale(air, 1, 1)
  local puffs = 0
  flying.n = 0
  for i = 1, count do
    local rest = Rest[i]
    if Life[i] > 0 and (not rest or rest > laid) then
      local x, z, h, size = X[i], Z[i], H[i], Size[i]
      if not rest then
        local n = tick - Since[i]
        x, z, h = x + VX[i] * n, z + VZ[i] * n, h + n * (VH[i] - GRAVITY / 2 * (n - 1))
      end
      x = x + ox
      local y = z - h / 2 + oy
      if x > left and x < right and y > top and y < bottom then
        local age, seed, turn = tick - Born[i], Seed[i], Turn[i] + Spin[i] * (tick - Since[i])
        if rest then lay(flying, i, x, y, tick, full)
        elseif Fx.cases then
          -- end over end, about the way from the eye more or less, so that it is seen
          add_case(flying, i, x, y, h, seed % 13 * .1 - .6, seed + turn, 1)
        else
          add(flying, i, x, y, h, turn, seed + turn * .4, turn * .7, turn % 2.4 < .5 and .95 or 0)
        end
        if age < SMOKES and size > 4 and puffs < MAX_PUFFS then
          local t = age / SMOKES
          puffs = puffs + 1
          PX[puffs], PY[puffs], PH[puffs], PR[puffs], PA[puffs], PSeed[puffs] = x, y - 2 - 3 * t, h + 4 + 6 * t, size * (.4 + .9 * t), .4 * (1 - t), seed
        end
      end
    end
  end
  air.n = puffs
end)

local function show(l)
  if l.n == 0 then return end
  N.shift(l, l.n, l[1], l[2])
  local n = N.room("shards", l.n)
  if n > 0 then (Fx.cases or Fx.shards)(l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11], n) end
end

N.on("draw2", "casings", function()
  show(lying)
  show(flying)
  if air.n > 0 and Fx.puffs then
    N.shift(air, air.n, PX, PY)
    local n = N.room("puffs", air.n)
    if n > 0 then Fx.puffs(PX, PY, PH, PR, PA, .8, .8, .78, PSeed, n) end
  end
end)
