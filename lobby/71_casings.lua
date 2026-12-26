-- Shell casings: cannons and machine guns throw out brass, which spins, bounces, comes to lie and fades away in a few seconds.
--
-- Their way is a row of leaps, as that of the shards in 68_debris.lua, so that one costs little but its drawing. They are flat pictures of
-- cartridge cases that face the player, drawn by Paint.cases, or plates in a btm without it.
if not Paint.shards then return end
local N = Slopify

local MAX_CASINGS = 400   -- at a time: no more are thrown until some have gone
local MOST_A_TICK = 30    -- thrown in one tick
local MAX_PUFFS = 40
local SHELL = 4           -- the kind of shot that has a casing; lasers, missiles, flames, bombs and lightning have none
local GRAVITY = .2        -- pixels a tick, each tick
local BOUNCE, SLIDE, BOUNCES = .42, .6, 3
local SPIN = {.3, .7}     -- radians a tick, either way
local SMOKES = 26         -- ticks
local LIES = {{45, 90}, {75, 150}}       -- ticks that one lies there, the least at level 0 and at 100, and the most
local FADES = 30          -- the last of them, in which it fades
-- A cartridge case is about as wide as the barrel it came out of, in pixels. As drawn, a machine gun's barrel is 2 to 2.5 wide, a tank's 2.5 and
-- most of the heavy guns' 3; and it is so many times as long as it is wide, a machine gun's and a heavy gun's.
local NARROW, WIDE = 2.1, 3.2
local SHORT, LONG = 2.6, 3.6
local WAIT = 2            -- ticks a shot has to show which way it flies

local all, count = {}, 0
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

-- Says when to look at the ground again: on the way down in every third tick, and as soon as it is as low as at the last look.
local function plan(c, n)
  local h, vh, since, ground = c.h, c.vh, c.since, max(c.ground + 1, N.sea)
  local at = n + -(c.seed + since + n) % 3
  while n < at and h + n * (vh - GRAVITY / 2 * (n - 1)) > ground do n = n + 1 end
  c.next = since + n
end

-- Throws one out of a gun whose shot flies along dx, dz (0, 0 when that isn't known).
local function eject(x, z, h, dx, dz, size, wide)
  if count >= MAX_CASINGS then return end
  if dx == 0 and dz == 0 then
    local turn = rnd(0, 2 * math.pi)
    dx, dz = math.cos(turn), math.sin(turn)
  end
  local side, back = rnd(.7, 1.7) + size * .06, rnd(0, .6)
  local breech = 3 + size                                      -- behind the muzzle
  local much = rnd(.92, 1.08)
  wide = wide * Slop(1, 1.1) * much
  x, z = x - dx * breech, z - dz * breech
  local c = {
    x = x, z = z, h = h, vx = -dz * side - dx * back, vz = dx * side - dz * back, vh = rnd(1.5, 2.6) * Slop(1, 1.35),
    born = N.tick, since = N.tick, left = BOUNCES, turn = rnd(0, 6), spin = rnd(SPIN[1], SPIN[2]) * (math.random(2) * 2 - 3),
    size = size * Slop(1, 1.9) * much, wide = wide, long = SHORT + (LONG - SHORT) * min(1, max(0, (wide - NARROW) / .5)),
    shade = rnd(.86, 1), seed = math.random(1, 60000), ground = N.ground(x // 1, z // 1) or 0,
  }
  count = count + 1
  all[count] = c
  plan(c, c.vh // GRAVITY + 1 | 0)
end

-- Its next leap, or its rest; false when it is gone.
local function look(c)
  local at = c.next
  local n = at - c.since
  local x, z, h, vh = c.x + c.vx * n, c.z + c.vz * n, c.h + n * (c.vh - GRAVITY / 2 * (n - 1)), c.vh - GRAVITY * n
  local ground = N.ground(x // 1, z // 1) or 0
  c.ground = ground
  if ground < N.sea and h <= N.sea then
    if N.water then N.dust(x, z, N.sea, 0, 0, .45, .1, 1.5, 3 + c.size * .7, .55, 13, .88, .94, 1) end
    return false
  end
  if h > ground + 1 then
    plan(c, n + 1)
    return true
  end
  c.x, c.z, c.h, c.turn, c.since = x, z, ground + 1, c.turn + c.spin * n, at
  if c.left > 0 and vh < -.7 then
    c.vh, c.vx, c.vz, c.left, c.spin = -vh * BOUNCE, c.vx * SLIDE + rnd(-.2, .2), c.vz * SLIDE + rnd(-.2, .2), c.left - 1, c.spin * .7
    plan(c, c.vh // GRAVITY + 1 | 0)
  else
    c.next, c.ends = nil, at + floor(rnd(Slop(LIES[1][1], LIES[1][2]), Slop(LIES[2][1], LIES[2][2])))
  end
  return true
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
  local most, more, thrown = min(MOST_A_TICK, MAX_CASINGS - count), Slop(1, 3.4), 0
  for i = 1, n do
    local f = fired[i]
    local size = f.kind == SHELL and casing(f.shot.weapon) or 0
    if size > 0 and thrown < most then
      local s = f.shot
      local many = min(most - thrown, floor(more + noise(s.sx + s.sz, tick)))
      thrown = thrown + many
      local w = {x = f.x, z = f.z, h = f.h, size = size, wide = wides[f.shot.weapon], many = many, born = tick, key = key(s.tick, s.weapon, s.sx, s.sz)}
      local dx, dz = s.x - s.sx, s.z - s.sz
      if dx * dx + dz * dz > 9 then throw(w, dx, dz) else waiting[#waiting + 1] = w end
    end
  end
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
  local kept = 0
  for i = 1, count do
    local c = all[i]
    local here = true
    while here and c.next and c.next <= tick do here = look(c) end
    if here and not (c.ends and c.ends <= tick) then
      kept = kept + 1
      all[kept] = c
    end
  end
  for i = kept + 1, count do all[i] = nil end
  count = kept
end)

-- ---- the frame's lists, as Paint.cases takes them; and as Paint.shards does, for plates

local X, Y, H, Long, Angle, Red, Green, Blue, Thick, Alpha = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local Tilt, Heat = {}, {}
local shown, air, PX, PY, PH, PR, PA, PSeed = {n = 0}, {n = 0}, {}, {}, {}, {}, {}, {}

N.on("build2", "casings", function()
  if not N.stale(shown, 1, 1) then return end
  N.stale(air, 1, 1)
  local tick, left, top, right, bottom, ox, oy = N.tick, N.edges()
  local n, puffs, flat = 0, 0, Paint.cases
  for i = 1, count do
    local c = all[i]
    local x, z, h, turn, seed = c.x, c.z, c.h, c.turn, c.seed
    if c.next then
      local t = tick - c.since
      x, z, h, turn = x + c.vx * t, z + c.vz * t, h + t * (c.vh - GRAVITY / 2 * (t - 1)), turn + c.spin * t
    end
    x = x + ox
    local y = z - h / 2 + oy
    if x > left and x < right and y > top and y < bottom then
      local there, shade = c.ends and min(1, (c.ends - tick) / FADES) or 1, c.shade
      n = n + 1
      X[n], Y[n], H[n], Angle[n] = x, y, h, turn
      Red[n], Green[n], Blue[n] = shade, .7 * shade, .2 * shade
      if flat then Long[n], Thick[n], Alpha[n] = c.wide * c.long, 1 / c.long, there
      -- a plate can't fade: it shrinks
      else Long[n], Tilt[n], Heat[n] = c.size * there, .95 + seed % 7 * .06, c.next and turn % 2.4 < .5 and .95 or 0 end
      local age = tick - c.born
      if age < SMOKES and c.size > 4 and puffs < MAX_PUFFS then
        local t = age / SMOKES
        puffs = puffs + 1
        PX[puffs], PY[puffs], PH[puffs], PR[puffs], PA[puffs], PSeed[puffs] = x, y - 2 - 3 * t, h + 4 + 6 * t, c.size * (.4 + .9 * t), .4 * (1 - t), seed
      end
    end
  end
  shown.n, air.n = n, puffs
end)

N.on("draw2", "casings", function()
  if shown.n > 0 then
    N.shift(shown, shown.n, X, Y)
    local n = N.room(Paint.cases and "cases" or "shards", shown.n)
    if n == 0 then                        -- others have used it up
    elseif Paint.cases then Paint.cases(X, Y, H, Long, Angle, Red, Green, Blue, Thick, Alpha, n)
    else Paint.shards(X, Y, H, Long, Tilt, Angle, 0, Red, Green, Blue, Heat, n) end
  end
  if air.n > 0 and Paint.puffs then
    N.shift(air, air.n, PX, PY)
    local n = N.room("puffs", air.n)
    if n > 0 then Paint.puffs(PX, PY, PH, PR, PA, .8, .8, .78, PSeed, n) end
  end
end)
