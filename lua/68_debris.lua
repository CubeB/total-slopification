-- What flies and drifts: hard shards and soft dust, and light flakes. Any script may throw some; this one is always on.
--
-- Each kind is a ring of a fixed size, the oldest giving way. Shards move tick by tick, bounce and come to rest; the places of dust
-- and flakes are worked out from their age.
local N = Slopify
local MAX_SHARDS, MAX_DUST, MAX_FLAKES = 1400, 800, 600
local GRAVITY = .24       -- pixels a tick, each tick
local BOUNCE, SLIDE = .36, .55              -- what a bounce leaves of the speed up, and along the ground
local LOW = .9            -- a slower one than this stays down
local BOUNCES = 2
local FADE = 45           -- ticks in which one that lay there sinks away; btm shapes a shard by its size and colour, so these stay
local TRAIL = 3           -- ticks between the puffs of a smoking one

local X, Z, H, VX, VZ, VH, Ground, Born, Life = {}, {}, {}, {}, {}, {}, {}, {}, {}
local Size, Red, Green, Blue, Heat, Seed, Left, Smoky, Rest = {}, {}, {}, {}, {}, {}, {}, {}, {}
local nextShard, shardCount = 0, 0

-- Throws a shard from a place of the map: the speed in pixels a tick, the size in pixels, heat from 0 to 1.
function N.shard(x, z, h, vx, vz, vh, size, life, r, g, b, heat, smoky)
  if not Fx.shards then return end
  local i = nextShard % MAX_SHARDS + 1
  nextShard = i
  if i > shardCount then shardCount = i end
  X[i], Z[i], H[i], VX[i], VZ[i], VH[i], Ground[i], Born[i], Life[i] = x, z, h, vx, vz, vh, N.ground(x // 1, z // 1) or h, N.tick, life
  Size[i], Red[i], Green[i], Blue[i], Heat[i], Seed[i], Left[i], Smoky[i], Rest[i] =
    size, r, g, b, heat, math.random(1, 1000), BOUNCES, smoky or false, false
end

local PX, PZ, PH, PVX, PVZ, PVH, PBorn, PLife, From, To = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local PAlpha, PRed, PGreen, PBlue, PSeed, PDrag = {}, {}, {}, {}, {}, {}
local nextDust, dustCount = 0, 0

-- Lets go a puff of dust that slows down by `drag` a tick and widens from one radius to the other. It may be born later.
function N.dust(x, z, h, vx, vz, vh, drag, from, to, alpha, life, r, g, b, later)
  local i = nextDust % MAX_DUST + 1
  nextDust = i
  if i > dustCount then dustCount = i end
  PX[i], PZ[i], PH[i], PVX[i], PVZ[i], PVH[i], PBorn[i], PLife[i], From[i], To[i] = x, z, h, vx, vz, vh, N.tick + (later or 0), life, from, to
  PAlpha[i], PRed[i], PGreen[i], PBlue[i], PSeed[i], PDrag[i] = alpha, r, g, b, math.random(1, 1000), drag
end

local FX, FZ, FH, FVX, FVZ, Fall, Floor, FBorn, FLife = {}, {}, {}, {}, {}, {}, {}, {}, {}
local FSize, FRed, FGreen, FBlue, FHeat, FSeed = {}, {}, {}, {}, {}, {}
local nextFlake, flakeCount = 0, 0

-- Lets go a flake (ash, a leaf, confetti), which sways as it sinks by `fall` pixels a tick and lies where it lands, at the height of
-- the ground (or the sea) that it began over.
function N.flake(x, z, h, vx, vz, fall, size, life, r, g, b, heat)
  if not Fx.shards then return end
  local i = nextFlake % MAX_FLAKES + 1
  nextFlake = i
  if i > flakeCount then flakeCount = i end
  FX[i], FZ[i], FH[i], FVX[i], FVZ[i], Fall[i], Floor[i] = x, z, h, vx, vz, fall, math.max(N.sea, N.ground(x // 1, z // 1) or 0)
  FBorn[i], FLife[i], FSize[i], FRed[i], FGreen[i], FBlue[i], FHeat[i], FSeed[i] = N.tick, life, size, r, g, b, heat or 0, math.random(1, 1000)
end

local function fly(i, tick)
  local x, z, h, vh = X[i] + VX[i], Z[i] + VZ[i], H[i] + VH[i], VH[i] - GRAVITY
  local ground = Ground[i]
  if vh < 0 and (h <= ground or (i + tick) % 3 == 0) then
    ground = N.ground(x // 1, z // 1) or ground
    Ground[i] = ground
  end
  local sea = N.sea
  if ground < sea and h <= sea and vh < 0 then
    -- into the water, with a splash
    if N.water then N.dust(x, z, sea, 0, 0, .5, .1, 2, 5 + Size[i], .5, 14, .85, .92, 1) end
    Life[i] = 0
    return
  end
  if h <= ground and vh < 0 then
    h = ground
    if vh < -LOW and Left[i] > 0 then
      vh, VX[i], VZ[i], Left[i] = -vh * BOUNCE, VX[i] * SLIDE, VZ[i] * SLIDE, Left[i] - 1
    else
      Rest[i] = tick
    end
  end
  X[i], Z[i], H[i], VH[i] = x, z, h, vh
end

N.on("frame", "debris", function()
  local tick = N.tick
  for i = 1, shardCount do
    if tick - Born[i] < Life[i] and not Rest[i] then
      for _ = 1, N.steps do
        if not Rest[i] and Life[i] > 0 then fly(i, tick) end
      end
      if Smoky[i] and (tick + i) % TRAIL == 0 and tick - Born[i] < 45 then
        local s = Size[i]
        N.dust(X[i], Z[i], H[i], 0, 0, .25, .02, s * .6, s * 1.8, .4, 26, .3, .28, .27)
      end
    end
  end
end)

-- The lists for Fx.shards and Fx.puffs.
local shards, SX, SY, SH, SS, A1, A2, A3, SR, SG, SB, SHeat = {n = 0}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local puffs, DX, DY, DH, DR, DA, CR, CG, CB, DSeed = {n = 0}, {}, {}, {}, {}, {}, {}, {}, {}, {}

N.on("build2", "debris", function()
  if not N.stale(shards, 1, 1) then return end
  N.stale(puffs, 1, 1)
  local tick, screen, visible, exp = N.tick, N.screen, N.visible, math.exp
  local n = 0
  for i = 1, shardCount do
    local age, life = tick - Born[i], Life[i]
    if age >= 0 and age < life then
      local h, size = H[i], Size[i]
      if Rest[i] and life - age < FADE then h = h - size * (1 - (life - age) / FADE) end
      local x, y = screen(X[i], Z[i], h)
      if visible(x, y, size) then
        n = n + 1
        local turned, seed = (Rest[i] or tick) - Born[i], Seed[i]
        SX[n], SY[n], SH[n], SS[n] = x, y, h, size
        A1[n], A2[n], A3[n] = seed + turned * (.08 + seed % 7 * .05), seed * 2 + turned * (.05 + seed % 5 * .06), seed * 3 + turned * .07
        SR[n], SG[n], SB[n] = Red[i], Green[i], Blue[i]
        SHeat[n] = Heat[i] * exp(-age * .03)
      end
    end
  end

  local sin = math.sin
  for i = 1, flakeCount do
    local age, life = tick - FBorn[i], FLife[i]
    if age >= 0 and age < life then
      local down, seed, size = Fall[i], FSeed[i], FSize[i]
      local most = (FH[i] - Floor[i]) / down               -- the ticks until it lands
      local air = age < most and age or most > 0 and most or 0
      local h = FH[i] - down * air
      local x, y = screen(FX[i] + FVX[i] * air + 5 * sin(air * .09 + seed), FZ[i] + FVZ[i] * air + 3 * sin(air * .07 + seed * 2), h)
      if life - age < FADE then h, y = h - size * (1 - (life - age) / FADE), y + size * (1 - (life - age) / FADE) / 2 end
      if visible(x, y, size) then
        n = n + 1
        SX[n], SY[n], SH[n], SS[n] = x, y, h, size
        A1[n], A2[n], A3[n] = seed + air * .11, seed * 2 + air * (.05 + seed % 5 * .02), seed * 3 + air * .04
        SR[n], SG[n], SB[n], SHeat[n] = FRed[i], FGreen[i], FBlue[i], FHeat[i] * exp(-age * .03)
      end
    end
  end
  shards.n = n

  n = 0
  for i = 1, dustCount do
    local age, life = tick - PBorn[i], PLife[i]
    if age >= 0 and age < life then
      local drag, t = PDrag[i], age / life
      local way = (1 - exp(-drag * age)) / drag
      local h = PH[i] + PVH[i] * way
      local x, y = screen(PX[i] + PVX[i] * way, PZ[i] + PVZ[i] * way, h)
      local radius = From[i] + (To[i] - From[i]) * t ^ .6
      if visible(x, y, radius) then
        n = n + 1
        DX[n], DY[n], DH[n], DR[n], DA[n] = x, y, h, radius, PAlpha[i] * (1 - t) ^ 1.4
        CR[n], CG[n], CB[n], DSeed[n] = PRed[i], PGreen[i], PBlue[i], PSeed[i]
      end
    end
  end
  puffs.n = n
  N.size(shards, shards.n + n)
end)

N.on("draw", "debris", function()
  if shards.n > 0 then
    N.shift(shards, shards.n, SX, SY)
    Fx.shards(SX, SY, SH, SS, A1, A2, A3, SR, SG, SB, SHeat, N.room("shards", shards.n))
  end
  if puffs.n > 0 and Fx.puffs then
    N.shift(puffs, puffs.n, DX, DY)
    Fx.puffs(DX, DY, DH, DR, DA, CR, CG, CB, DSeed, N.room("puffs", puffs.n))
  end
end)
