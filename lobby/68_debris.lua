-- What flies and drifts: hard shards and soft dust, and light flakes. Any script may throw some; this one is always on.
--
-- Each kind is a ring of a fixed size, the oldest giving way. All places are worked out from the age. A shard's way is a row of leaps,
-- each of which ends on the ground or in the water.
local N = Slopify
local MAX_SHARDS, MAX_DUST, MAX_FLAKES = 1400, 800, 600
local GRAVITY = .24       -- pixels a tick, each tick
local BOUNCE, SLIDE = .36, .55              -- what a bounce leaves of the speed up, and along the ground
local LOW = .9            -- a slower one than this stays down
local BOUNCES = 2
local FADE = 45           -- ticks in which one that lay there sinks away; btm shapes a shard by its size and colour, so these stay
local TRAIL = 3           -- ticks between the puffs of a smoking one
local SMOKES = 45         -- ticks that it smokes
local LATE = 9          -- after a jump of the game, only the places where it lands are looked at in what is longer ago than this
local LIE = 3             -- ticks between two looks for the shards that lie in view
local FALLS = 8           -- pixels a tick up or down the screen that a falling one makes at most, for telling when it can come into view
local exp, abs, min, ceil = math.exp, math.abs, math.min, math.ceil

-- A leap begins at X, Z, H in the tick Since, with the speeds V.; Next is the tick of the next look at the ground, or of its end,
-- false for one that lies or is gone, and Rest the one from which it lay. Until the tick Hide it can't come into view.
local X, Z, H, VX, VZ, VH, Since, Next, Ground, Born, Life = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local Size, Red, Green, Blue, Heat, Seed, Left, Hide, Rest, Spin1, Spin2 = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local nextShard, shardCount = 0, 0
local aloft, aloftCount = {}, 0             -- the places of those that fly, all whose Next is set
local smoking, smokingBorn, smokingCount = {}, {}, 0         -- of those that smoke, and when they were thrown
local landed, landedCount = {}, 0           -- and of those that came to lie since the list of them was made

-- Says when to look at the ground again, from the leap's tick `n` on: as soon as it is as low as the ground was at the last look, or as
-- the sea, and on the way down in every third tick too, unless it is hidden or that is long past.
local function plan(i, n)
  local h, vh, since, ground = H[i], VH[i], Since[i], Ground[i]
  if ground < N.sea then ground = N.sea end
  local up, high = vh + GRAVITY / 2, h - ground
  local at = high > 0 and ceil((up + (up * up + 2 * GRAVITY * high) ^ .5) / GRAVITY) or n
  if Hide[i] <= since + n and since + n > N.tick - LATE then at = min(at, n + -(i + since + n) % 3) end
  Next[i] = min(since + (at > n and at or n), Born[i] + Life[i])
end

-- Throws a shard from a place of the map: the speed in pixels a tick, the size in pixels, heat from 0 to 1.
function N.shard(x, z, h, vx, vz, vh, size, life, r, g, b, heat, smoky)
  if not Paint.shards then return end
  local i = nextShard % MAX_SHARDS + 1
  nextShard = i
  if i > shardCount then shardCount = i end
  if not Next[i] then
    aloftCount = aloftCount + 1
    aloft[aloftCount] = i
  end
  local seed = math.random(1, 1000)
  X[i], Z[i], H[i], VX[i], VZ[i], VH[i], Ground[i], Since[i], Born[i], Life[i] = x, z, h, vx, vz, vh, N.ground(x // 1, z // 1) or h, N.tick, N.tick, life
  Size[i], Red[i], Green[i], Blue[i], Heat[i], Seed[i], Left[i], Hide[i], Rest[i] = size, r, g, b, heat, seed, BOUNCES, 0, false
  if smoky then
    smokingCount = smokingCount + 1
    smoking[smokingCount], smokingBorn[smokingCount] = i, N.tick
  end
  Spin1[i], Spin2[i] = .08 + seed % 7 * .05, .05 + seed % 5 * .06
  plan(i, vh > 0 and vh // GRAVITY + 1 | 0 or 1)                -- the first tick on the way down
end

-- Where one that flies is after `n` ticks of its leap.
local function where(i, n) return X[i] + VX[i] * n, Z[i] + VZ[i] * n, H[i] + n * (VH[i] - GRAVITY / 2 * (n - 1)) end

local PX, PZ, PH, PVX, PVZ, PVH, PBorn, PLife, From, To = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local PAlpha, PRed, PGreen, PBlue, PSeed, PDrag, PHide = {}, {}, {}, {}, {}, {}, {}
local nextDust, dustCount = 0, 0

-- Lets go a puff of dust that slows down by `drag` a tick and widens from one radius to the other. It may be born later.
function N.dust(x, z, h, vx, vz, vh, drag, from, to, alpha, life, r, g, b, later)
  local i = nextDust % MAX_DUST + 1
  nextDust = i
  if i > dustCount then dustCount = i end
  PX[i], PZ[i], PH[i], PVX[i], PVZ[i], PVH[i], PBorn[i], PLife[i], From[i], To[i] = x, z, h, vx, vz, vh, N.tick + (later or 0), life, from, to
  PAlpha[i], PRed[i], PGreen[i], PBlue[i], PSeed[i], PDrag[i], PHide[i] = alpha, r, g, b, math.random(1, 1000), drag, 0
end

local FX, FZ, FH, FVX, FVZ, Fall, Floor, FBorn, FLife = {}, {}, {}, {}, {}, {}, {}, {}, {}
local FSize, FRed, FGreen, FBlue, FHeat, FSeed = {}, {}, {}, {}, {}, {}
local nextFlake, flakeCount = 0, 0

-- Lets go a flake (ash, a leaf, confetti), which sways as it sinks by `fall` pixels a tick and lies where it lands, at the height of
-- the ground (or the sea) that it began over.
function N.flake(x, z, h, vx, vz, fall, size, life, r, g, b, heat)
  if not Paint.shards then return end
  local i = nextFlake % MAX_FLAKES + 1
  nextFlake = i
  if i > flakeCount then flakeCount = i end
  FX[i], FZ[i], FH[i], FVX[i], FVZ[i], Fall[i], Floor[i] = x, z, h, vx, vz, fall, math.max(N.sea, N.ground(x // 1, z // 1) or 0)
  FBorn[i], FLife[i], FSize[i], FRed[i], FGreen[i], FBlue[i], FHeat[i], FSeed[i] = N.tick, life, size, r, g, b, heat or 0, math.random(1, 1000)
end

-- Looks at the ground below one that comes down. There it ends its leap: with a splash, a bounce, or for good.
local function look(i)
  local at, ground, sea = Next[i], Ground[i], N.sea
  local n = at - Since[i]
  local x, z, h = where(i, n)
  if h <= ground or (i + at) % 3 == 0 then
    ground = N.ground(x // 1, z // 1) or ground
    Ground[i] = ground
  end
  if ground < sea and h <= sea then
    if N.water then N.dust(x, z, sea, 0, 0, .5, .1, 2, 5 + Size[i], .5, 14, .85, .92, 1) end
    X[i], Z[i], H[i] = where(i, n - 1)
    Life[i], Next[i] = 0, false
  elseif h > ground then
    plan(i, n + 1)
  else
    local vh = VH[i] - GRAVITY * n
    X[i], Z[i], H[i], Since[i] = x, z, ground, at
    if vh < -LOW and Left[i] > 0 then
      vh = -vh * BOUNCE
      VX[i], VZ[i], VH[i], Left[i] = VX[i] * SLIDE, VZ[i] * SLIDE, vh, Left[i] - 1
      plan(i, vh // GRAVITY + 1 | 0)
    else
      Rest[i], Next[i] = at, false
      landedCount = landedCount + 1
      landed[landedCount] = i
    end
  end
end

-- The lists for Paint.shards and Paint.puffs. The shards that lie have one of their own, which isn't made in every tick; in the other are
-- those that fly, or that have come to lie since, and the flakes.
local function columns() return {n = 0, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}} end      -- as Paint.shards takes them
local lying, flying = columns(), columns()
local lain = {}           -- the places of those that lay when that list was made
local puffs, DX, DY, DH, DR, DA, CR, CG, CB, DSeed = {n = 0}, {}, {}, {}, {}, {}, {}, {}, {}, {}

-- Looks at one whose time has come; false when it flies no longer.
local function wake(i, tick)
  local over = Born[i] + Life[i]
  while Next[i] and Next[i] <= tick do
    if over <= tick then Next[i] = false else look(i) end
  end
  return Next[i]
end

N.on("frame", "debris", function()
  local tick = N.tick
  local next, all, n = Next, aloft, 0
  if N.dropping then                                           -- in the order in which they were thrown
    for i = 1, shardCount do
      if next[i] and wake(i, tick) then
        n = n + 1
        all[n] = i
      end
    end
    aloftCount = n
  else
    for k = aloftCount, 1, -1 do
      local i = all[k]
      if next[i] <= tick and not wake(i, tick) then            -- the last one takes its place
        all[k] = all[aloftCount]
        aloftCount = aloftCount - 1
      end
    end
  end
  n = 0
  for k = 1, smokingCount do
    local i, born = smoking[k], smokingBorn[k]
    local age = tick - born
    if Born[i] == born and age >= 0 and age < SMOKES and (next[i] or Rest[i] == tick) then
      n = n + 1
      smoking[n], smokingBorn[n] = i, born
      if (tick + i) % TRAIL == 0 then
        local s = Size[i]
        local x, z, h = X[i], Z[i], H[i]
        if next[i] then x, z, h = where(i, tick - Since[i]) end
        N.dust(x, z, h, 0, 0, .25, .02, s * .6, s * 1.8, .4, 26, .3, .28, .27)
      end
    end
  end
  smokingCount = n
  if landedCount > MAX_SHARDS then landedCount, lying.tick = 0, nil end      -- no list was made for long: the view is covered
end)

-- What depends on whole numbers of ticks only, worked out once: what is left of the heat by the age, how far dust has gone by the age, for each
-- drag, and how far it has widened and thinned out, by the life and the age.
local cool = setmetatable({}, {__index = function(all, age)
  local v = exp(-age * .03)
  all[age] = v
  return v
end})
local ways = setmetatable({}, {__index = function(all, drag)
  local way = setmetatable({}, {__index = function(one, age)
    local v = (1 - exp(-drag * age)) / drag
    one[age] = v
    return v
  end})
  all[drag] = way
  return way
end})
local widen, thin = setmetatable({}, {__index = function(all, key)
  local v = ((key & 0xffff) / (key >> 16)) ^ .6
  all[key] = v
  return v
end}), setmetatable({}, {__index = function(all, key)
  local v = (1 - (key & 0xffff) / (key >> 16)) ^ 1.4
  all[key] = v
  return v
end})

-- When the view has moved, all may be in it again.
local hiddenX, hiddenY, hiddenTick
local zeros = {}
for i = 1, MAX_SHARDS do zeros[i] = 0 end
local function unhide()
  if N.scrollX == hiddenX and N.scrollY == hiddenY and N.tick >= hiddenTick then return end
  hiddenX, hiddenY, hiddenTick = N.scrollX, N.scrollY, N.tick
  table.move(zeros, 1, shardCount, 1, Hide)
  table.move(zeros, 1, dustCount, 1, PHide)
end

-- Adds shards in view to a list: `count` of them, those in the places that `places` holds, or, without it, in the first ones of the ring.
local function addShards(l, places, count)
  local tick, left, top, right, bottom, ox, oy = N.tick, N.edges()
  local xs, ys, hs, sizes, a1, a2, a3, reds, greens, blues, heats = l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11]
  local n, half = l.n, GRAVITY / 2
  for k = 1, count do
    local i = places and places[k] or k
    local age, life, rest = 0, 0
    if Hide[i] <= tick then age, life, rest = tick - Born[i], Life[i], Rest[i] end
    if age < life and age >= 0 and (rest or places ~= landed) then      -- one that landed may have been thrown again
      local x, y, h, size = X[i], Z[i], H[i], Size[i]
      if not rest then
        local t = tick - Since[i]
        x, y, h = x + VX[i] * t, y + VZ[i] * t, h + t * (VH[i] - half * (t - 1))
      elseif life - age < FADE then
        h = h - size * (1 - (life - age) / FADE)
      end
      x, y = x + ox, y + oy - h / 2
      if x + size > left and x - size < right and y + size > top and y - size < bottom then
        n = n + 1
        local turned, seed, heat = (rest or tick) - Born[i], Seed[i], Heat[i]
        xs[n], ys[n], hs[n], sizes[n] = x, y, h, size
        a1[n], a2[n], a3[n] = seed + turned * Spin1[i], seed * 2 + turned * Spin2[i], seed * 3 + turned * .07
        reds[n], greens[n], blues[n], heats[n] = Red[i], Green[i], Blue[i], heat > 0 and heat * cool[age] or 0
      elseif not rest then
        local wide = x < left and left - x or x - right
        local far = y < top and top - y or y - bottom
        if wide > size then
          Hide[i] = tick + (wide - size) / (abs(VX[i]) + .01)
        elseif far > size then
          Hide[i] = tick + (far - size) / (abs(VZ[i]) + FALLS)
        end
      end
    end
  end
  l.n = n
end

local function addFlakes(l)
  local tick, sin, left, top, right, bottom, ox, oy = N.tick, math.sin, N.edges()
  local xs, ys, hs, sizes, a1, a2, a3, reds, greens, blues, heats = l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11]
  local n = l.n
  for i = 1, flakeCount do
    local age, life = tick - FBorn[i], FLife[i]
    if age >= 0 and age < life then
      local down, seed, size = Fall[i], FSeed[i], FSize[i]
      local most = (FH[i] - Floor[i]) / down               -- the ticks until it lands
      local air = age < most and age or most > 0 and most or 0
      local h = FH[i] - down * air
      local x, y = ox + FX[i] + FVX[i] * air + 5 * sin(air * .09 + seed), oy + FZ[i] + FVZ[i] * air + 3 * sin(air * .07 + seed * 2) - h / 2
      if life - age < FADE then h, y = h - size * (1 - (life - age) / FADE), y + size * (1 - (life - age) / FADE) / 2 end
      if x + size > left and x - size < right and y + size > top and y - size < bottom then
        n = n + 1
        xs[n], ys[n], hs[n], sizes[n] = x, y, h, size
        a1[n], a2[n], a3[n] = seed + air * .11, seed * 2 + air * (.05 + seed % 5 * .02), seed * 3 + air * .04
        reds[n], greens[n], blues[n], heats[n] = FRed[i], FGreen[i], FBlue[i], FHeat[i] * cool[age]
      end
    end
  end
  l.n = n
end

local function addDust()
  local tick, left, top, right, bottom, ox, oy = N.tick, N.edges()
  local n, hide = 0, PHide
  for i = 1, dustCount do
    local age, life = -1, 0
    if hide[i] <= tick then age, life = tick - PBorn[i], PLife[i] end
    if age >= 0 and age < life then
      local way, key = ways[PDrag[i]][age], life << 16 | age
      local h, from = PH[i] + PVH[i] * way, From[i]
      local x, y = ox + PX[i] + PVX[i] * way, oy + PZ[i] + PVZ[i] * way - h / 2
      local radius = from + (To[i] - from) * widen[key]
      if x + radius > left and x - radius < right and y + radius > top and y - radius < bottom then
        n = n + 1
        DX[n], DY[n], DH[n], DR[n], DA[n] = x, y, h, radius, PAlpha[i] * thin[key]
        CR[n], CG[n], CB[n], DSeed[n] = PRed[i], PGreen[i], PBlue[i], PSeed[i]
      else
        -- it slows down: if it is farther out than it can go and widen, it stays so
        local most, on = To[i], 1 / PDrag[i] - way
        local across, along = abs(PVX[i]) * on + most, (abs(PVZ[i]) + abs(PVH[i]) / 2) * on + most
        if x + across < left or x - across > right or y + along < top or y - along > bottom then hide[i] = PBorn[i] + life end
      end
    end
  end
  puffs.n = n
end

N.on("build2", "debris", function()
  unhide()
  -- the commander's drop has all in one list, in the order in which they were thrown
  if not N.dropping and N.stale(lying, LIE, 1) then
    local n = 0
    for i = 1, shardCount do
      if Rest[i] and Life[i] > 0 then
        n = n + 1
        lain[n] = i
      end
    end
    lying.n, landedCount = 0, 0
    addShards(lying, lain, n)
    flying.tick = nil                                            -- or one would be in both
  end
  if not N.stale(flying, 1, 1) then return end
  N.stale(puffs, 1, 1)
  flying.n = 0
  if N.dropping then
    lying.n = 0
    addShards(flying, nil, shardCount)
  else
    addShards(flying, aloft, aloftCount)
    addShards(flying, landed, landedCount)
  end
  addFlakes(flying)
  addDust()
  N.size(flying, lying.n + flying.n + puffs.n)
end)

local function show(l)
  if l.n == 0 then return end
  N.shift(l, l.n, l[1], l[2])
  local n = N.room("shards", l.n)
  if n > 0 then Paint.shards(l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11], n) end
end

N.on("draw", "debris", function()
  show(lying)
  show(flying)
  if puffs.n > 0 and Paint.puffs then
    N.shift(puffs, puffs.n, DX, DY)
    Paint.puffs(DX, DY, DH, DR, DA, CR, CG, CB, DSeed, N.room("puffs", puffs.n))
  end
end)
