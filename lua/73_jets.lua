-- Jet trails: vapour from the wing tips of aircraft, more of it in a turn; smoke and fire behind those that are badly hit; and those
-- shot down go on falling, spinning and in flames, along a burning spiral.
--
-- A trail is made of pieces, each from one place where the player saw the aircraft to the next. They stay there and thin out; an
-- aircraft that goes out of sight adds none, and one that comes back begins anew. The spiral is made up: it tells nothing of the match.
if not Paint.trails or not Paint.puffs then return end
local N = Slopify

local PARTS = 5           -- the pieces are looked at by fifths, one in each tick
local MAX_PIECES = 200 * PARTS              -- of the 2048 there may be in a frame; the oldest give way
local LEAVING = 200       -- so many of the oldest are fading when the ring is full
local MAX_ENDS = 200      -- and the pieces that reach from the last place to the aircraft itself
local MAX_SHOWN = 1200   -- pieces of all kinds in a frame
local MAX_PUFFS = 140
local MAX_FALLING = 20
local SLOW = 2            -- pixels a tick: a slower aircraft leaves nothing
local LONG, SHORT = 56, 18                  -- pixels of a piece, straight on and in a turn
local BEND = .07          -- radians since the last piece that make a turn of it
local MANY = 24           -- aircraft; with more, each has longer pieces
local CROWD = 45          -- and with more than this, one line from the tail instead of two
local HURT = .4           -- the part of its health below which an aircraft burns
local LOST = 90           -- pixels in a tick that are no way flown
local HIGH = 24           -- pixels over the ground from which one that is shot down still falls
local GRAVITY, SLOWER = .11, .085           -- on plates, and on a whole aircraft, which is to be seen as it turns
local SPIN, SPINS, FASTEST = .09, .006, .36         -- radians a tick that one which falls turns at first, how much that grows a tick, and at most
local DIVE, NOSE = .75, .022                        -- how far its nose goes down, and how fast
local BROAD = 40          -- pixels: a wider one turns flat, like a leaf; of the others half do, and half roll around their length
local BLAZE = 4           -- ticks for which the same of its faces burn
local TWIST = .5          -- radians a tick of the corkscrew
local VAPOUR, SMOKE, FIRE = 1, 2, 3         -- what a piece is of

local floor, min, max, sin, cos, sqrt, pi = math.floor, math.min, math.max, math.sin, math.cos, math.sqrt, math.pi
local function rnd(from, to) return from + (to - from) * math.random() end

-- The pieces' columns: the two ends in map positions with the height, how strong they are there and when they were made; the colour.
local AX, AZ, AH, AS, AT, BX, BZ, BH, BS, BT = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local Of, Wide, Red, Green, Blue = {}, {}, {}, {}, {}
local count, last, made = 0, 0, 0

local function piece(of, wide, ax, az, ah, as, at, bx, bz, bh, bs, bt, r, g, b)
  local i = last % MAX_PIECES + 1
  last, made = i, made + 1
  if i > count then count = i end
  AX[i], AZ[i], AH[i], AS[i], AT[i], BX[i], BZ[i], BH[i], BS[i], BT[i] = ax, az, ah, as, at, bx, bz, bh, bs, bt
  Of[i], Wide[i], Red[i], Green[i], Blue[i] = of, wide, r, g, b
end

-- Puffs of smoke and fire: a ring too, the place worked out from the age.
local PX, PZ, PH, PVX, PVZ, PVH, PBorn, PLife, PFrom, PTo, PHot, PSeed = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local lastPuff, puffCount = 0, 0
local function puff(x, z, h, vx, vz, vh, life, from, to, hot)
  local i = lastPuff % MAX_PUFFS + 1
  lastPuff = i
  if i > puffCount then puffCount = i end
  PX[i], PZ[i], PH[i], PVX[i], PVZ[i], PVH[i], PBorn[i], PLife[i], PFrom[i], PTo[i], PHot[i], PSeed[i] =
    x, z, h, vx, vz, vh, N.tick, life, from, to, hot, math.random(1, 1000)
end

-- One tick of a corkscrew behind `o`, which is at x, z, h now: ribbons of smoke and one of fire that wind around its way, and puffs
-- of both, `behind` ticks after it, so that it can be seen. `screw` keeps where the ribbons ended a tick ago, to go on from there.
local function corkscrew(o, x, z, h, vx, vz, tick, wide, size, strong, puffs, behind)
  local s = o.screw
  if not s or tick - s.tick > N.steps + 1 then
    s = {}
    o.screw = s
  end
  local d = max(.01, sqrt(vx * vx + vz * vz))
  local nx, nz = -vz / d, vx / d
  local before = s.tick
  s.tick = tick
  for k = 1, 3 do
    local turn = tick * TWIST + o.seed + k * 2 * pi / 3
    local side, up = cos(turn) * wide, sin(turn) * wide
    local px, pz, ph = x + nx * side, z + nz * side, max(h + up, 0)
    if before then
      if k == 3 then
        piece(FIRE, size, s[7], s[8], s[9], strong, before, px, pz, ph, strong, tick, 3.4, 1.5, .35)
      else
        piece(SMOKE, size, s[k * 3 - 2], s[k * 3 - 1], s[k * 3], strong, before, px, pz, ph, strong, tick, .13, .125, .12)
      end
    end
    s[k * 3 - 2], s[k * 3 - 1], s[k * 3] = px, pz, ph
  end
  for i = 1, floor(puffs + math.random()) do
    local hot, t = i % 2 == 1, math.random() + (behind or 0)
    puff(x - vx * t, z - vz * t, h - (behind and o.vh * t or 0), rnd(-.2, .2), rnd(-.2, .2), rnd(.1, .4), floor(hot and rnd(8, 14) or rnd(24, 40)), size * rnd(.9, 1.3),
      size * (hot and .6 or rnd(2.2, 3)), hot)
  end
end

-- ---- the aircraft in sight

local crowd = false
local jets = {}           -- by unit: where it is, how it flies, `at` the last place of its trail, `l` and `r` its wing tips now

-- Vapour is white, and only Slop 101 has it in all the colours of the rainbow. From the middle of the slider on it is less bright, as
-- the glow grows: else it would look like neon tubes.
local function vapour(id)
  if N.level > 100 then return N.wild(1.5, 1.55, 1.6, id) end
  local dim = 1 - math.max(0, N.level - 40) / 60 * .25
  return 1.5 * dim, 1.55 * dim, 1.6 * dim
end

local function trail(j, id, tick)
  local at = j.at
  local r, g, b = vapour(id)
  if crowd then
    piece(VAPOUR, 1.4, at.x, at.z, at.h, at.strong, at.tick, j.bx, j.bz, j.h, j.strong, tick, r, g, b)
    return
  end
  piece(VAPOUR, 1, at.lx, at.lz, at.h, at.strong, at.tick, j.lx, j.lz, j.h, j.strong, tick, r, g, b)
  piece(VAPOUR, 1, at.rx, at.rz, at.h, at.strong, at.tick, j.rx, j.rz, j.h, j.strong, tick, r, g, b)
end

local function between(a, b) return (a - b + pi) % (2 * pi) - pi end

local function fly(j, u, tick, many)
  local passed = tick - j.seen
  local dx, dz, class = u.x - j.x, u.z - j.z, u.class
  local fresh = j.type ~= u.type or passed > N.steps or passed < 1 or dx * dx + dz * dz > (LOST * passed) ^ 2
  j.x, j.z, j.h, j.seen, j.type, j.wide = u.x, u.z, u.y, tick, u.type, class.width
  if fresh then
    if N.modelSoon then N.modelSoon(u.type) end
    j.vx, j.vz, j.turn, j.speed, j.way, j.at, j.screw = 0, 0, 0, 0, nil, nil, nil
    return
  end
  local keep = .6 ^ passed
  dx, dz = dx / passed, dz / passed
  j.vx, j.vz = dx + (j.vx - dx) * keep, dz + (j.vz - dz) * keep
  local speed = sqrt(j.vx * j.vx + j.vz * j.vz)
  j.speed = speed

  local health = class.health
  if u.health >= 0 and health > 0 and u.health < health * HURT and speed > .5 then
    local bad = 1 - u.health / (health * HURT)
    -- in a crowd every other tick
    if not crowd or (tick + u.id) % 2 == 0 then corkscrew(j, u.x, u.z, u.y, j.vx, j.vz, tick, (5 + 5 * bad) * Slop(1, 1.6), (1.6 + 1.6 * bad) * Slop(1, 1.5), .5 + .5 * bad,
      (.3 + bad) * Slop(1, 2) / many) end
  else
    j.screw = nil
  end

  if speed < SLOW then
    j.at = nil
    return
  end
  local way = math.atan(j.vz, j.vx)
  local bend = j.way and math.abs(between(way, j.way)) / passed or 0
  j.way = way
  j.turn = j.turn + (min(1, bend * speed * .9) - j.turn) * .3
  -- always a thin line, and a lot of vapour in a hard turn
  j.strong = min(1, speed / 6) * min(1, Slop(.55, .75) + j.turn)
  local wing, back = class.width * .46 / speed, class.length * .2 / speed
  local bx, bz, nx, nz = u.x - j.vx * back, u.z - j.vz * back, -j.vz * wing, j.vx * wing
  j.bx, j.bz, j.lx, j.lz, j.rx, j.rz = bx, bz, bx + nx, bz + nz, bx - nx, bz - nz
  local at = j.at
  if at then
    local far, turned = sqrt((bx - at.x) ^ 2 + (bz - at.z) ^ 2), math.abs(between(way, at.way))
    if far < SHORT * many or far < LONG * many and turned < BEND then return end
    trail(j, u.id, tick)
  else
    at = {}
    j.at = at
  end
  at.x, at.z, at.lx, at.lz, at.rx, at.rz, at.h, at.strong, at.tick, at.way = bx, bz, j.lx, j.lz, j.rx, j.rz, u.y, at.x and j.strong or 0, tick, way
end

-- ---- those that are shot down in the air: what is left goes on the way it flew, turning and falling, to the ground

local falling = {}
local function shotDown(u)
  local j, ground = jets[u.id], N.ground(u.x // 1, u.z // 1)
  if not j or not ground or u.y - max(ground, N.sea) < HIGH or #falling == MAX_FALLING then return end
  local way = j.way or rnd(0, 2 * pi)
  -- by the mod's shaders it is plates that are lit, as dots would not be
  local model = not N.shaded() and N.model and N.model(u.type)
  local flat = model and (j.wide > BROAD or math.random() < .5)
  falling[#falling + 1] = {x = u.x, z = u.z, h = u.y, way = way, speed = max(2.5, min(7, j.speed)), vh = rnd(.6, 1.6),
    turn = rnd(.02, .05), side = math.random() < .5 and -1 or 1, wide = max(10, min(60, j.wide)), seed = math.random(1, 1000),
    model = model, owner = u.owner, flat = flat, yaw = way, pitch = 0, roll = 0, spin = SPIN, age = 0}
end

local function crash(f, h, wet)
  N.addBlast(f.x // 1 | 0, f.z // 1 | 0, h, floor((50 + f.wide) * Slop(1, 2)), wet)
  if N.scorch then N.scorch(f.x, f.z, (20 + f.wide * .4) * Slop(1, 1.6)) end
  for i = 1, floor(Slop(9, 20)) do
    local turn, fast, hot = rnd(0, 2 * pi), rnd(.4, 2.4), i % 2 == 0
    local vx, vz = cos(turn) * fast, sin(turn) * fast
    if wet then
      N.dust(f.x, f.z, h, vx, vz, rnd(.6, 3), .07, 4, rnd(9, 16), .7, math.random(20, 40), .85, .93, 1)
    else
      N.dust(f.x, f.z, h + 4, vx, vz, rnd(.4, 2.4), .07, 5, rnd(12, 24), .65, math.random(18, 50), hot and 3 or .2, hot and 1.4 or .18, hot and .35 or .17)
      N.shard(f.x, f.z, h + 3, vx, vz, rnd(1.5, 4.5), rnd(2, 6), math.random(150, 400), .4, .4, .42, hot and .9 or 0, i % 5 == 0)
    end
  end
end

-- Whether it is down.
local function fall(f, tick)
  f.vh = max(-5, f.vh - (f.model and SLOWER or GRAVITY))
  f.turn = min(.2, f.turn + .0022)                               -- the spiral gets tighter
  f.speed = f.speed * .99
  f.way = f.way + f.turn * f.side
  f.age, f.spin, f.pitch = f.age + 1, min(FASTEST, f.spin + SPINS), min(f.flat and DIVE * .45 or DIVE, f.pitch + NOSE)
  if f.flat then
    f.yaw, f.roll = f.yaw + f.spin * f.side, .35 * sin(f.age * .13)
  else
    f.yaw, f.roll = f.way, f.roll + f.spin * f.side
  end
  local vx, vz = cos(f.way) * f.speed, sin(f.way) * f.speed
  f.x, f.z, f.h = f.x + vx, f.z + vz, f.h + f.vh
  local ground = N.ground(f.x // 1, f.z // 1)
  if not ground then return true end                             -- off the map
  local wet = ground < N.sea
  ground = max(ground, N.sea)
  if f.h <= ground then
    crash(f, ground, wet)
    return true
  end
  f.vx, f.vz = vx, vz
  if tick % 3 == 0 then
    N.shard(f.x, f.z, f.h, rnd(-1, 1), rnd(-1, 1), rnd(-.5, 1), rnd(1, 2.5), math.random(14, 30), 1, .7, .3, 1)
  end
end

N.on("frame", "jets", function()
  local tick, steps = N.tick, N.steps
  if N.dropping then return end                                  -- the drop is to be seen alone
  local dead = N.deaths()
  for i = 1, #dead do shotDown(dead[i]) end
  local planes, n = N.planes()
  local many = max(1, n / MANY)
  crowd = n > CROWD
  for i = 1, n do
    local u = planes[i]
    local j = jets[u.id]
    if not j then
      j = {x = u.x, z = u.z, seen = -1000, seed = math.random(1, 1000)}
      jets[u.id] = j
    end
    fly(j, u, tick, many)
  end
  for id, j in pairs(jets) do
    if j.seen ~= tick then
      if j.at then trail(j, id, j.seen) end                      -- it ends where the player last saw it
      j.at, j.screw = nil, nil
      if tick - j.seen > steps + 3 then jets[id] = nil end       -- a death may be told a little later
    end
  end
  local size = Slop(1, 1.5)
  for i = #falling, 1, -1 do
    local f, down = falling[i], false
    for _ = 1, steps do down = down or fall(f, tick) end
    if down then
      table.remove(falling, i)
    elseif f.vx then
      corkscrew(f, f.x, f.z, f.h, f.vx, f.vz, tick, (4 + f.wide * .06) * size, (2.6 + f.wide * .03) * size, 1, Slop(1.4, 3), f.model and 1.5 or nil)
    end
  end
end)

-- ---- the frame's lists

-- What the end of a piece looks like by its age: half its width, what is left of it, and how far the wind has taken it.
local LOOKS = {{1.5, 4, 8.5, 100, 190, 1.1}, {1.2, 3.2, 5, 50, 90, 1}, {1.6, 1, 1.4, 11, 17, .7}}
local looks, looksOf = {{}, {}, {}}, nil
local function look()
  if looksOf == N.level then return end
  looksOf = N.level
  for k, v in ipairs(LOOKS) do
    local life = floor(Slop(v[4], v[5]))
    local half, fade, drift = {}, {}, {}
    for age = 0, life do
      local t = age / life
      half[age] = v[1] + Slop(v[2], v[3]) * t ^ .7
      fade[age] = min(1, Slop(.8, 1) * min(1, .4 + age / 5)) * (1 - t) ^ v[6]
      drift[age] = age * .05 + 5 * t * t
    end
    looks[k].life, looks[k].half, looks[k].fade, looks[k].drift = life, half, fade, drift
  end
end

local function columns() return {n = 0, upTo = 0, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}} end
local parts, new = {}, columns()           -- the older pieces, and those that aren't in their part yet with the ends at the aircraft
for i = 1, PARTS do parts[i] = columns() end

local left, top, right, bottom = 0, 0, 0, 0      -- the view, and as much around it as a piece is long
local function add(l, of, wide, ax, az, ah, as, aAge, bx, bz, bh, bs, bAge, r, g, b)
  if ax < left or ax > right or az - ah / 2 < top or az - ah / 2 > bottom then return end
  local k = looks[of]
  local life, half, fade, drift = k.life, k.half, k.fade, k.drift
  if bAge < 0 or bAge >= life then return end
  if aAge > life then aAge = life end
  local da, db = drift[aAge], drift[bAge]
  ax, az, bx, bz = ax + da, az - ah / 2 - da * .3, bx + db, bz - bh / 2 - db * .3
  local n = l.n + 1
  l.n = n
  l[1][n], l[2][n], l[3][n], l[4][n], l[5][n], l[6][n] = ax, az, bx, bz, half[aAge] * wide, half[bAge] * wide
  l[7][n], l[8][n], l[9][n], l[10][n], l[11][n], l[12][n], l[13][n] = ah, bh, as * fade[aAge], bs * fade[bAge], r, g, b
end

local function addPiece(l, i, tick)
  local stays = count == MAX_PIECES and min(1, ((i - last - 1) % MAX_PIECES) / LEAVING) or 1
  add(l, Of[i], Wide[i], AX[i], AZ[i], AH[i], AS[i] * stays, tick - AT[i], BX[i], BZ[i], BH[i], BS[i] * stays, tick - BT[i], Red[i], Green[i], Blue[i])
end

local air, DX, DY, DH, DR, DA, CR, CG, CB, DSeed = {n = 0}, {}, {}, {}, {}, {}, {}, {}, {}, {}
local function buildPuffs(tick)
  local n, exp = 0, math.exp
  local _, _, _, _, ox, oy = N.edges()
  for i = 1, puffCount do
    local age, life = tick - PBorn[i], PLife[i]
    if age >= 0 and age < life then
      local t, way = age / life, (1 - exp(-.05 * age)) / .05
      local h = PH[i] + PVH[i] * way
      local x, y = PX[i] + PVX[i] * way, PZ[i] + PVZ[i] * way - h / 2
      local radius = PFrom[i] + (PTo[i] - PFrom[i]) * t ^ .6
      if N.visible(x + ox, y + oy, radius) then
        n = n + 1
        DX[n], DY[n], DH[n], DR[n], DSeed[n] = x, y, h, radius, PSeed[i]
        if PHot[i] then
          DA[n], CR[n], CG[n], CB[n] = .85 * (1 - t) ^ .7, 3.4, 2 * (1 - t) + .4, .7 * (1 - t) ^ 2 + .1
        else
          local grey = .12 + .2 * t
          DA[n], CR[n], CG[n], CB[n] = .5 * (1 - t) ^ 1.2, grey, grey * .97, grey * .95
        end
      end
    end
  end
  air.n = n
end

-- As Slopify.stale, but a list's turn comes at a tick of its own, whatever else goes on in the battle.
local function due(list, every, phase)
  if list.tick ~= N.tick and N.tick % every == phase then list.tick = nil end
  return N.stale(list, 2 * every, 0, true)
end

N.on("build2", "jets", function()
  local tick = N.tick
  look()
  left, top, right, bottom = N.left - 80, N.top - 80, N.left + N.width + 80, N.top + N.height + 80
  if count > 0 then
    for p = 1, PARTS do
      local l = parts[p]
      if due(l, PARTS, p - 1) then
        l.n, l.upTo = 0, made
        for i = (p - 1) * MAX_PIECES // PARTS + 1, min(count, p * MAX_PIECES // PARTS) do addPiece(l, i, tick) end
        new.tick = nil                                           -- or a piece would be in both lists
      end
    end
  end
  if due(new, 1, 0) then
    new.n = 0
    local oldest = made
    for p = 1, PARTS do oldest = min(oldest, parts[p].upTo) end
    for number = max(oldest, made - MAX_PIECES) + 1, made do
      local i = (number - 1) % MAX_PIECES + 1
      if number > parts[(i - 1) * PARTS // MAX_PIECES + 1].upTo then addPiece(new, i, tick) end
    end
    local most = new.n + MAX_ENDS
    for id, j in pairs(jets) do
      local at = j.at
      if at and new.n < most then
        local r, g, b = vapour(id)
        local a, b0 = tick - at.tick, tick - j.seen
        if crowd then
          add(new, VAPOUR, 1.4, at.x, at.z, at.h, at.strong, a, j.bx, j.bz, j.h, j.strong, b0, r, g, b)
        else
          add(new, VAPOUR, 1, at.lx, at.lz, at.h, at.strong, a, j.lx, j.lz, j.h, j.strong, b0, r, g, b)
          add(new, VAPOUR, 1, at.rx, at.rz, at.h, at.strong, a, j.rx, j.rz, j.h, j.strong, b0, r, g, b)
        end
      end
    end
  end
  if due(air, 1, 0) then buildPuffs(tick) end
end)

local free = 0            -- the pieces that this frame may still show
local function show(l)
  if l.n == 0 then return end
  N.shift(l, l.n, l[1], l[2], l[3], l[4])
  local n = N.room("trails", min(l.n, free))
  free = free - n
  if n > 0 then Paint.trails(l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11], l[12], l[13], n) end
end

-- What is left of those that fall: the aircraft itself, or a few plates that tumble together, as Paint.shards takes them, for one whose
-- model can't be read.
local SX, SY, SH, SS, A1, A2, A3, Heat = {}, {}, {}, {}, {}, {}, {}, {}

N.on("draw2", "jets", function()
  free = MAX_SHOWN
  show(new)
  for p = 1, PARTS do show(parts[p]) end
  if air.n > 0 then
    N.shift(air, air.n, DX, DY)
    local n = N.room("puffs", air.n)
    if n > 0 then Paint.puffs(DX, DY, DH, DR, DA, CR, CG, CB, DSeed, n) end
  end
  local tick, plates = N.tick, 0
  for i = 1, #falling do
    local f = falling[i]
    local x, y = N.screen(f.x, f.z, f.h)
    if N.visible(x, y, 200) then
      local flicker = .8 + .4 * N.noise(tick, f.seed)
      N.light(x, y, Slop(90, 170), 2 * flicker, .95 * flicker, .3 * flicker, f.h)
      for k = 1, f.model and 0 or 3 do
        local turn = tick * (.21 + .05 * k) + f.seed + k * 2
        plates = plates + 1
        SX[plates], SY[plates], SH[plates] = x + cos(turn) * f.wide * .12 * k, y + sin(turn) * f.wide * .08 * k, f.h + k
        SS[plates], A1[plates], A2[plates], A3[plates], Heat[plates] = f.wide * (.55 - .1 * k), turn, turn * .7, turn * 1.3, k == 2 and .8 or .25
      end
    end
  end
  plates = N.room("shards", plates)
  if plates > 0 then Paint.shards(SX, SY, SH, SS, A1, A2, A3, .3, .3, .33, Heat, plates) end
end)

-- "last" is under the smoke and the lights.
N.on("last", "jets", function()
  if not N.drawModel or #falling == 0 then return end
  local blaze = N.tick // BLAZE
  for i = 1, #falling do
    local f = falling[i]
    local x, y = N.screen(f.x, f.z, f.h)
    if f.model and N.visible(x, y, f.model.wide) then
      N.drawModel(f.model, x, y, f.yaw, f.pitch, f.roll, f.owner, min(1, f.age / 30), blaze + f.seed)
    end
  end
  N.sendModels()
end)
