-- The drop: as a match begins, each commander in sight falls from the sky, burning, and its impact leaves a crater, throws up earth
-- and dust, and fells the trees around it, one after another as the shockwave gets to them.
--
-- It is a picture only: the commander stands there all the while and takes orders. One that walks off is landed at once.
local N = Slopify
if not N.fresh or not Paint.lift or not Paint.topples then return end

local WATCH = 15          -- ticks after the start in which a commander that comes into view still falls
local FALL = 52           -- ticks
local SWELL = .15         -- how much the light of its fire swells and sinks, as a part of its brightness
local HURRY = 8           -- the ticks left to one that walks off
local WALKED = 20         -- pixels
local CURVE = 1.7         -- how much it speeds up
local FRONT = 13          -- pixels a tick that the shockwave runs, for the trees
local TOPPLE = 20         -- ticks that a tree takes to fall
local SMOKES = 900        -- ticks that a crater smokes
local LOOK = 30           -- ticks between two looks for trees that are gone
local MOST = 32           -- commanders; btm lifts no more
local ALONE = 100         -- ticks after the impact in which N.dropping is still true
local TIMBER = 200        -- trees that one drop fells, the nearest, and that lie in one view: each costs btm time in every frame

local drops, known, felled = {}, {}, {}
local lying = {}          -- [cell] = true: the trees that still stood there at the last look
local up = false          -- whether a commander was still falling in the last tick

local function rnd(from, to) return from + (to - from) * math.random() end

local function begin(u, tick)
  known[u.id] = true
  drops[#drops + 1] = {id = u.id, x = u.x, z = u.z, fromX = u.x, fromZ = u.z, h = u.y, begun = tick, lands = tick + FALL, wide = u.class.width,
    seed = math.random(1, 1000)}
end

-- How high over the ground it still is. Half of a height shows on the screen, so this is from well above the view.
local function height(d, tick)
  local t = 1 - (d.lands - tick) / FALL
  return math.max(0, math.min(4000, 2 * N.height + 700) * (1 - math.max(0, t) ^ CURVE))
end

local function fellTrees(d)
  local reach = Slop(300, 620)
  local trees = N.trees(d.x, d.z, reach)
  table.sort(trees, function(a, b) return a.far < b.far end)
  local count = 0
  for _, t in ipairs(trees) do
    if count < TIMBER and not lying[t.cx << 16 | t.cz] then
      t.starts = N.tick + t.far // FRONT + math.random(0, 4)
      t.heading = math.atan(t.z - d.z, t.x - d.x) + rnd(-.25, .25)
      t.burnt = math.max(0, math.min(.7, 1.1 - t.far / (reach * .4)))
      t.down = rnd(1.05, 1.22)                             -- radians; lying flat a tree's picture would be a mere line
      count = count + 1
      felled[#felled + 1] = t
      lying[t.cx << 16 | t.cz] = true
    end
  end
end

local function impact(d)
  local x, z, h = d.x, d.z, d.h
  local ground = N.ground(x // 1, z // 1) or h
  d.wet = ground < N.sea
  d.hit, d.radius = N.tick, Slop(46, 78)
  if d.wet then h = N.sea end
  d.h = h
  N.addBlast(x, z, h, math.floor(Slop(520, 760)), d.wet)
  N.addBlast(x, z, h, math.floor(Slop(300, 480)), d.wet)
  -- a wall of dust, or of spray, that rolls outward
  local wall, r, g, b = math.floor(Slop(70, 150)), .62, .52, .4
  if d.wet then r, g, b = .8, .9, 1 end
  for i = 1, wall do
    local turn, fast = 2 * math.pi * i / wall + rnd(-.05, .05), rnd(.75, 1.15) * Slop(9, 17)
    local light = rnd(.85, 1.1)
    N.dust(x, z, h + 4, math.cos(turn) * fast, math.sin(turn) * fast, rnd(.1, .7), .045, rnd(8, 14), rnd(34, 60), .75, math.random(50, 85),
      math.min(1, r * light), math.min(1, g * light), math.min(1, b * light))
  end
  for _ = 1, math.floor(Slop(40, 80)) do                 -- a fireball
    local turn, fast, hot = rnd(0, 2 * math.pi), rnd(.5, 7), rnd(.6, 1)
    if d.wet then hot = 0 end
    N.dust(x, z, h + 6, math.cos(turn) * fast, math.sin(turn) * fast, rnd(.5, 5), .09, rnd(14, 24), rnd(20, 44), .8, math.random(12, 26),
      d.wet and .9 or 3.2 * hot, d.wet and 1 or 1.8 * hot * hot, d.wet and 1 or .5 * hot * hot)
  end
  for _ = 1, math.floor(Slop(14, 30)) do                 -- and a column that goes up
    N.dust(x + rnd(-14, 14), z + rnd(-14, 14), h, rnd(-.5, .5), rnd(-.5, .5), rnd(2, 6), .04, rnd(10, 18), rnd(35, 65), .55,
      math.random(60, 110), r * .7, g * .7, b * .7)
  end
  if d.wet then return end
  for i = 1, math.floor(Slop(110, 420)) do
    local turn, way, dark = rnd(0, 2 * math.pi), rnd(.6, 4.5) * Slop(1, 1.4), rnd(.55, 1.1)
    N.shard(x, z, h + 3, math.cos(turn) * way, math.sin(turn) * way, rnd(2.5, 9), rnd(1.5, 6), math.random(140, 400),
      .42 * dark, .32 * dark, .21 * dark, i % 3 == 0 and 1 or 0, i % 12 == 0)
  end
  fellTrees(d)
end

local function falling(d, tick)
  -- fire and smoke are left behind above it, and it sheds sparks
  local up = height(d, tick)
  local way = height(d, tick - 1) - up + 10              -- what it fell in this tick, to leave no gaps
  if up > 2 * N.height then return end                   -- nobody sees it yet
  local count = math.floor(Slop(6, 10))
  for i = 1, count do
    local h = d.h + 20 + up + way * (i - math.random()) / count
    local hot = rnd(.6, 1)
    N.dust(d.x + rnd(-7, 7), d.z + rnd(-4, 4), h, rnd(-.5, .5), 0, rnd(.5, 2), .05, rnd(14, 22), rnd(5, 9), .7, math.random(6, 13),
      3 * hot, 1.7 * hot * hot, .5 * hot * hot)
    if i % 2 == 0 then
      N.dust(d.x + rnd(-9, 9), d.z + rnd(-5, 5), h, rnd(-.4, .4), 0, rnd(.3, 1), .03, rnd(10, 14), rnd(22, 36), .45, math.random(30, 55),
        .3, .27, .25, 7)
    end
    N.shard(d.x + rnd(-8, 8), d.z, h, rnd(-2.2, 2.2), rnd(-1.4, 1.4), rnd(1, 5), rnd(1, 2.4), math.random(12, 30), 1, .65, .25, 1)
  end
end

local function lookAtTrees()
  if #felled == 0 then return end
  local standing = N.standing(lying)
  for i = #felled, 1, -1 do
    local t = felled[i]
    -- reclaimed, burnt down, or something else stands there now
    if standing[t.cx << 16 | t.cz] ~= t.type then table.remove(felled, i) end
  end
end

N.on("frame", "drop", function()
  local tick = N.tick
  local units, n
  if tick <= WATCH + 1 or up then units, n = N.landUnits() end
  up = false
  if tick <= WATCH + 1 then
    for i = 1, n do
      if units[i].class.commander and #drops < MOST and not known[units[i].id] then begin(units[i], tick) end
    end
  end
  N.dropping = false        -- while this is true the other effects keep out of it
  for _, d in ipairs(drops) do
    if not d.hit or tick - d.hit < ALONE then N.dropping = true end
    if not d.hit then
      up = true
      for i = 1, n do
        local u = units[i]
        if u.id == d.id then
          if math.abs(u.x - d.fromX) + math.abs(u.z - d.fromZ) > WALKED then d.lands = math.min(d.lands, tick + HURRY) end
          d.x, d.z, d.h = u.x, u.z, u.y
        end
      end
      if tick >= d.lands then impact(d) else falling(d, tick) end
    elseif not d.wet and tick - d.hit < SMOKES and tick % 5 == 0 then
      local fade = 1 - (tick - d.hit) / SMOKES
      N.dust(d.x + rnd(-.5, .5) * d.radius, d.z + rnd(-.3, .3) * d.radius, d.h, rnd(0, .25), 0, rnd(.4, .9), .01, 4, rnd(12, 24), .4 * fade, 70,
        .3, .28, .27)
    end
  end
  if tick % LOOK == 0 then lookAtTrees() end
end)

-- The felled trees as Paint.topples takes them.
local CX, CZ, Angle, Heading, Burnt = {}, {}, {}, {}, {}

N.on("draw", "drop", function()
  local tick = N.tick
  for _, d in ipairs(drops) do
    local x, y = N.screen(d.x, d.z, d.h)
    if not d.hit then
      local up = height(d, tick)
      local t = math.max(0, 1 - (d.lands - tick) / FALL)
      Paint.lift(d.id, up)
      -- what burns around it, and its glow on the ground, which grows as it comes near. The fire's light has one slow swell in the whole
      -- fall: a flicker would be flashes of much of the view.
      local swell = 1 + SWELL * math.sin(2 * math.pi * (tick - d.begun) / FALL + d.seed)
      N.light(x, y - up / 2, Slop(130, 260), 2.2 * swell, 1.1 * swell, .4 * swell, d.h + up)
      N.light(x, y, 40 + Slop(160, 380) * t, 1.5 * t * t, .65 * t * t, .2 * t * t, d.h + 12)
      N.flare(x, y - up / 2 - 12, Slop(90, 170) * (.6 + .6 * t), .9 * swell, 1, .7, .35)
      N.flare(x, y - 8, Slop(60, 150) * t, .9 * t * t, 1, .5, .2)
    else
      local age = tick - d.hit
      if age < 16 then
        local fade = (1 - age / 16) ^ 2
        N.light(x, y, Slop(700, 1300), 3 * fade, 2.8 * fade, 2.4 * fade, d.h + 60)
        N.flare(x, y - 10, Slop(260, 520), 1.6 * fade, 1, .9, .7)
      end
      if not d.wet and Paint.marks and N.visible(x, y, d.radius * 2) then
        Paint.mark("crater", x, y, nil, nil, d.radius, nil, 1)
      end
    end
  end

  local n = 0
  for i = 1, #felled do
    local t = felled[i]
    local age = tick - t.starts
    local x, y = N.screen(t.x, t.z, t.h)
    if age > 0 and n < TIMBER and N.visible(x, y, 160) then
      n = n + 1
      CX[n], CZ[n], Heading[n] = t.cx, t.cz, t.heading
      -- slowly at first, and it springs up a little when it is down
      local part = age / TOPPLE
      local fall = part < 1 and part ^ 2.4 or 1 - .07 * math.exp(-(age - TOPPLE) * .15) * math.abs(math.sin((age - TOPPLE) * .45))
      Angle[n], Burnt[n] = t.down * fall, t.burnt * math.min(1, part)
    end
  end
  if n > 0 then Paint.topples(CX, CZ, Angle, Heading, Burnt, n) end
end)
