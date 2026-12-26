-- What the other scripts share, and the mod's only calls of Client.on.
--
-- A mod's scripts run in one Lua state, in name order, and a second Client.on for a name would replace the first. So each
-- script gives its functions here with Slopify.on, and they are called in that order. This script is always on.
-- Collect garbage when the memory has grown by a fifth, not when it has doubled, and be quick about it: a huge battle holds nearly
-- half of btm's 16 MiB.
collectgarbage("incremental", 120, 400)

local MAX_QUEUE = 1500    -- lights considered in a frame; 90_lights.lua shows the best of them
local MAX_BLASTS = 600    -- the game keeps 300 at once, and their light and rings live on for a while
local CROWDED = 400       -- with more than this, one goes as soon as its picture does
local FRAME_TICKS = 2     -- about how long an explosion's picture shows, to guess the age of one that came into sight late
local MOST_STEPS = 15     -- after a longer gap (a covered view), what happened in it is not made up for
local FAILURES = 3        -- errors after which a function is off for the match; btm drops a mod at its 20th uncaught one
local LEVELS = 64         -- the steps of Slopify.cut
local HEAVY = 1300        -- wake pieces, shards and puffs together that make a battle huge
local MARGIN = 64         -- pixels around the view that are built too

Slopify = {
  tick = -1,              -- the view's tick; all effects are functions of it, so that a paused game stands still
  steps = 0,              -- ticks since the frame before, 0 while paused
  lights = 0,             -- the lights queued in this frame, in the columns lx, ly, ...; lh is the height on the map
  lx = {}, ly = {}, lh = {}, lr = {}, lred = {}, lgreen = {}, lblue = {}, lpeak = {}, lweight = {},
  width = 640, height = 480,
  flares = 0,             -- the lens flares queued in this frame, in the columns fx, fy, ...
  fx = {}, fy = {}, fsize = {}, fstrong = {}, fred = {}, fgreen = {}, fblue = {},
  rings = 0,              -- the shockwaves queued in this frame, in the columns gx, gy, ...
  gx = {}, gy = {}, gr = {}, gw = {}, gs = {},
  flashes = 0, whiteR = 1, whiteG = 1, whiteB = 1,       -- the strongest flash asked for in this frame, 0 to 1, and its colour
  off = {},               -- [name] = true: the player switched this effect off
}
local N = Slopify
local left, top, right, bottom, ox, oy = 0, 0, 0, 0, 0, 0
local hooks = {frame = {}, build = {}, build2 = {}, draw = {}, draw2 = {}, last = {}, over = {}, drawscreen = {}, input = {}}
local blastTick, firedTick
local used = {}           -- [kind] = how many of the frame's things N.room has given
local kept = {}           -- and how many N.keep keeps

-- Registers a function for a callback. For "frame" and "draw" the name is that of an effect, which Slopify.off switches.
--
-- "frame" is for the work of a tick, and "build" for long lists: both run in btm's "frame" callback, which has an instruction
-- limit of its own. "draw" then only has to shift a list and hand it to Paint, which can be asked nowhere else. "build2" and "draw2" are
-- the same with another such limit, and come after those. "last" is a "draw" too, for what hands over the frame's queues.
-- "over" is the last of all, for what goes on top of the units and of the unexplored map: words and marks.
function N.on(hook, name, fn)
  local list = hooks[hook]
  list[#list + 1] = {name = name, fn = fn, failures = 0}
end

-- Whether the frame is drawn by the mod's shaders, and not by the painter's dots: 04_shaders.lua says when.
function N.shaded() return false end

-- How far a point of the screen goes as the view is shaken by the mod's shaders. They don't reach what is drawn over the view, so words
-- and marks go there by themselves: 0, 0 while nothing shakes, or the camera itself does. 04_shaders.lua has the other one.
function N.shaken(x, y) return 0, 0 end

-- Whether an effect's script is loaded and hasn't failed.
function N.works(name)
  local loaded = false
  for hook, list in pairs(hooks) do
    for _, e in ipairs(hook ~= "input" and list or {}) do
      if e.name == name then
        if e.failures >= FAILURES then return false end
        loaded = true
      end
    end
  end
  return loaded
end

-- Calls a hook's functions; true when one of them gave true. One that fails doesn't end the others.
local function call(hook, argument)
  local list, answer = hooks[hook], nil
  for i = 1, #list do
    local e = list[i]
    if e.failures < FAILURES and not N.off[e.name] then
      local ok, result = pcall(e.fn, argument)
      if not ok then
        e.failures = e.failures + 1
        Client.log(e.name .. (e.failures == FAILURES and " is off after: " or ": ") .. tostring(result))
      elseif result == true then
        answer = true
      end
    end
  end
  return answer
end

-- The view: the rectangle that is seen, and what Slopify.screen adds to a map position.
local function look(x, y, width, height, addX, addY)
  left, top, right, bottom = x, y, x + width, y + height
  ox, oy = addX, addY
end

Client.on("frame", function()
  local tick = Client.tick()
  local first = N.tick < 0
  N.steps = first and 0 or math.max(0, math.min(MOST_STEPS, tick - N.tick))
  N.tick = tick
  N.newFrame()
  for kind in pairs(kept) do kept[kind] = 0 end
  N.built = false
  local ui = UI.state()
  if not ui.covered then N.width, N.height = ui.viewW, ui.viewH end
  if N.painted then N.moveCamera(ui) end
  if N.steps > 0 or first then call("frame") end
  if ui.covered then return end
  -- The view may still scroll before it is drawn. So lists are built for a little more than the view, and N.shift moves them when it did.
  -- N.screen and N.visible are for the screen here too; N.left and N.top are in flat map positions, for lists that stay in those.
  N.scrollX, N.scrollY = ui.scrollX, ui.scrollZ
  look(ui.viewX - MARGIN, ui.viewY - MARGIN, ui.viewW + 2 * MARGIN, ui.viewH + 2 * MARGIN, ui.viewX - ui.scrollX, ui.viewY - ui.scrollZ)
  N.left, N.top, N.width, N.height = ui.scrollX - MARGIN, ui.scrollZ - MARGIN, right - left, bottom - top
  N.countFrame()
  N.built = true
  call("build")
  if not N.second then call("build2") end
end)
local function finish()
  call("draw2")
  call("last")
  call("over")
end
local function start()
  local ui = UI.state()
  N.view = ui
  if ui.covered then return end
  N.lights, N.flares, N.rings, N.flashes = 0, 0, 0, 0
  for kind in pairs(used) do used[kind] = 0 end
  look(ui.viewX, ui.viewY, ui.viewW, ui.viewH, ui.viewX - ui.scrollX, ui.viewY - ui.scrollZ)
  N.left, N.top, N.width, N.height = left, top, ui.viewW, ui.viewH
  N.placeBlasts()
  call("draw")
  return true
end
-- With Fx all is asked for in "draw". Without it what 03_paint.lua draws has to come in btm's own layers, so the effects ask in the first of
-- them, the ground's, and each layer then draws its part. Three callbacks have three times the instructions, too.
Client.on("drawground", function()
  if not N.painted then return end
  N.nextTurn()
  N.forget()
  if not start() then return end
  call("draw2")
  N.flush(1)
end)
Client.on("drawworld", function()
  if not N.painted or N.view.covered then return end
  call("last")
  N.flush(2)
end)
Client.on("draw", function()
  if N.painted then
    local ui = UI.state()
    if ui.covered then return end
    N.flush(3)
    call("over")
    if N.sendShaders then N.sendShaders(ui) end       -- 04_shaders.lua
  elseif start() and not N.second then
    finish()
  end
end)
-- A btm without the second pair of callbacks does all in the first.
N.second = pcall(function()
  Client.on("frame2", function() if N.built then call("build2") end end)
  Client.on("draw2", function() if not N.painted and not UI.state().covered then finish() end end)
end)
Client.on("drawscreen", function() call("drawscreen") end)
Client.on("input", function(event) return call("input", event) end)

-- A map position on the screen. Not UI.toScreen, which rounds down: the effects are smoother without.
function N.screen(x, z, h) return ox + x, oy + z - h / 2 end

-- Whether a circle on the screen touches the battle view.
function N.visible(x, y, r) return x + r > left and x - r < right and y + r > top and y - r < bottom end

-- The same two for loops over hundreds of things, where the calls would be most of the work: the edges of the view, and what is to be
-- added to a flat map position.
function N.edges() return left, top, right, bottom, ox, oy end

-- A steady "random" number from 0 to 1 for two integers: flicker that changes by tick and stops in a pause.
function N.noise(a, b)
  local n = (a * 374761393 + b * 668265263) & 0xffffffff
  n = ((n ~ (n >> 13)) * 1274126177) & 0xffffffff
  return ((n ~ (n >> 16)) & 0xffff) / 65535
end

-- The same, but swaying slowly between them, for what covers much of the view: it shall not flicker.
local SWAY = 12           -- ticks from one number to the next
function N.sway(tick, seed)
  local k, part = tick // SWAY, tick % SWAY / SWAY
  local a, b = N.noise(k, seed), N.noise(k + 1, seed)
  return a + (b - a) * part * part * (3 - 2 * part)
end

-- Whether a list made in "build" must be made again: `every` ticks have passed, or the view or the level has changed. If so,
-- it is taken to be made now, in places on the screen, or, for a list that is `flat`, in flat map positions.
--
-- In a huge battle all lists in one frame would be more than the instruction limit allows. So those of `turn` 0 and of 1 are
-- then made in alternate frames. `size` is how much there was in the list, for telling such a battle.
local sizes, heavy, frames = {}, false, 0
function N.size(list, size) sizes[list] = size end
function N.stale(list, every, turn, flat)
  if heavy and list.tick and frames % 2 ~= turn then return false end
  local age = N.tick - (list.tick or -1000)
  if age >= 0 and age < every and list.level == N.level and math.abs(N.scrollX - list.x) + math.abs(N.scrollY - list.y) < MARGIN / 2 then
    return false
  end
  list.tick, list.level, list.x, list.y, list.ox, list.oy = N.tick, N.level, N.scrollX, N.scrollY, flat and 0 or ox, flat and 0 or oy
  return true
end

function N.countFrame()
  local all = 0
  for _, size in pairs(sizes) do all = all + size end
  heavy, frames = all > HEAVY, frames + 1
end

-- Moves the first `n` places of a list from where they are to the screen. xs2 and ys2 are for things with two ends.
function N.shift(list, n, xs, ys, xs2, ys2)
  local dx, dy = ox - list.ox, oy - list.oy
  list.ox, list.oy = ox, oy
  if dx == 0 and dy == 0 then return end
  for i = 1, n do xs[i], ys[i] = xs[i] + dx, ys[i] + dy end
  if xs2 then
    for i = 1, n do xs2[i], ys2[i] = xs2[i] + dx, ys2[i] + dy end
  end
end

-- For choosing at most `most` of the first `n` values: those whose level is above the first number given are in, and of that
-- level as many as the second. A value's level is the value rounded down, to 63. Much cheaper than a sort.
local tally = {}
function N.cut(values, n, most)
  if n <= most then return -1, 0 end
  local floor, min = math.floor, math.min
  for i = 0, LEVELS - 1 do tally[i] = 0 end
  for i = 1, n do
    local l = min(LEVELS - 1, floor(values[i]))
    tally[l] = tally[l] + 1
  end
  local level, room = LEVELS - 1, most
  while level > 0 and tally[level] <= room do
    room = room - tally[level]
    level = level - 1
  end
  return level, room
end

-- Takes room for up to `n` more things of a kind in this frame, and says for how many there was: btm refuses a call that goes past
-- its limit, all of it. For "draw" only.
local MOST = {rings = 64, wakes = 4096, puffs = 2048, marks = 8192, shards = 4096, cases = 1024, topples = 1024, hazes = 256, trails = 2048,
  gusts = 64, builds = 128}
function N.most(limits) for kind, n in pairs(limits) do MOST[kind] = n end end
-- `mine` is for the one that kept some with N.keep, called in every "build2": the others leave it so many.
function N.keep(kind, n) kept[kind] = n end
function N.room(kind, n, mine)
  local got = math.max(0, math.min(n, MOST[kind] - (used[kind] or 0) - (not mine and kept[kind] or 0)))
  used[kind] = (used[kind] or 0) + got
  return got
end

-- Whether a flash that lights a large part of the view may begin now; for "frame". Fewer than 2 a second do, of all
-- effects together and at any speed of the game, as faster ones can harm. Those of one tick count as one. It shall rise and fade
-- once, without a flicker.
local FLASH_GAP = 600     -- milliseconds
local flashAt, flashTick
function N.mayFlash()
  local now = Client.time()
  if flashTick == N.tick then return true end
  if flashAt and now - flashAt < FLASH_GAP and now >= flashAt then return false end
  flashAt, flashTick = now, N.tick
  return true
end

-- Asks for the whole view to be tinted in this frame, `alpha` from 0 to 1; the strongest is shown. Only for a flash that N.mayFlash
-- let begin.
function N.flash(r, g, b, alpha)
  if alpha > N.flashes then N.flashes, N.whiteR, N.whiteG, N.whiteB = alpha, r, g, b end
end

-- What all large lights are to be multiplied by, that the view as a whole doesn't flash faster than N.mayFlash allows. `amount` is their
-- mean light over the view (while 72_drop.lua says N.dropping they are left as they are): it may fall at any time, but only creeps up until the next flash may begin. For "last".
local CREEP = .004        -- a tick
local holds = {}
function N.steady(name, amount)
  local s = holds[name] or {most = 0, scale = 1}
  holds[name] = s
  if N.steps == 0 and s.tick == N.tick and s.of == amount then return s.scale end
  -- in a frame that had no large light at all, this wasn't called
  local most = (s.tick and s.tick >= N.tick - N.steps and s.most or 0) + CREEP * N.steps
  s.most = (amount <= most or N.dropping or N.mayFlash()) and amount or most
  s.scale, s.tick, s.of = amount > 0 and s.most / amount or 1, N.tick, amount
  return s.scale
end

-- Queues a shockwave, in screen pixels: the picture is bent by up to `strength` of them. 90_lights.lua shows the strongest 64.
local MAX_RINGS = 1000
function N.ring(x, y, radius, width, strength)
  local n = N.rings
  if n >= MAX_RINGS or strength < .25 or not N.visible(x, y, radius + width) then return end
  n = n + 1
  N.rings = n
  N.gx[n], N.gy[n], N.gr[n], N.gw[n], N.gs[n] = x, y, radius, width, strength
end

-- Queues a light, in screen pixels, at height `h` of the map, from which the models around it are lit. 90_lights.lua dims
-- crowded ones and hands them to Paint. `weight` is for those of a beam, which
-- are never left out: how much one counts as crowding.
function N.light(x, y, radius, r, g, b, h, weight)
  local n = N.lights
  if n >= MAX_QUEUE or not N.visible(x, y, radius) then return end
  n = n + 1
  N.lights = n
  N.lx[n], N.ly[n], N.lh[n], N.lr[n] = x, y, h, radius
  N.lred[n], N.lgreen[n], N.lblue[n] = r, g, b
  N.lpeak[n], N.lweight[n] = math.max(r, g, b), weight or false
end

-- Queues a row of them for a beam, from x, y, h to where dx, dy, dh lead, in `pieces` steps; the first and the last are `wideEnd` times as
-- wide, `brightEnd` times as bright, and weigh `endWeight`.
function N.lightRow(x, y, h, dx, dy, dh, pieces, radius, r, g, b, weight, wideEnd, brightEnd, endWeight)
  local n, peak = N.lights, math.max(r, g, b)
  local lx, ly, lh, lr, lred, lgreen, lblue, lpeak, lweight = N.lx, N.ly, N.lh, N.lr, N.lred, N.lgreen, N.lblue, N.lpeak, N.lweight
  for k = 0, pieces do
    local t, reach = k / pieces, radius
    local ends = k == 0 or k == pieces
    if ends then reach = radius * wideEnd end
    local px, py = x + dx * t, y + dy * t
    if n < MAX_QUEUE and px + reach > left and px - reach < right and py + reach > top and py - reach < bottom then
      n = n + 1
      lx[n], ly[n], lh[n], lr[n] = px, py, h + dh * t, reach
      if ends then
        lred[n], lgreen[n], lblue[n], lpeak[n], lweight[n] = r * brightEnd, g * brightEnd, b * brightEnd, peak * brightEnd, endWeight
      else
        lred[n], lgreen[n], lblue[n], lpeak[n], lweight[n] = r, g, b, peak, weight
      end
    end
  end
  N.lights = n
end

-- Queues a lens flare, in screen pixels: `strength` 1 is a strong one. 88_lensflares.lua shows the strongest.
local MAX_FLARES = 600
function N.flare(x, y, size, strength, r, g, b)
  local n = N.flares
  if n >= MAX_FLARES or strength < .02 or not N.visible(x, y, 0) then return end
  n = n + 1
  N.flares = n
  N.fx[n], N.fy[n], N.fsize[n], N.fstrong[n], N.fred[n], N.fgreen[n], N.fblue[n] = x, y, size, strength, r, g, b
end

-- The light of each shot kind that has no colour of its own (btm's presentation-battle.md, 4.D.5).
local KIND = {
  [0] = {1, .5, .3},   -- beam, when its colour is black
  {1, .62, .28},       -- missile
  {.8, .7, 1},         -- lens
  {1, .6, .3},         -- a model that doesn't turn
  {1, .8, .45},        -- shell
  {1, .48, .14},       -- flame
  {1, .7, .4},         -- bomb
  {.6, .75, 1},        -- lightning, when its colour is black
}

-- Beams and lightning, the only shots whose own colour means one, and drawn as lines.
function N.isBeam(shot) return shot.kind == 0 or shot.kind == 7 end

-- A shot's light, its strongest part 1. A beam's is its own colour with most of the grey taken out.
local beams = {}          -- [palette index] = that colour, or false for black
function N.colour(shot)
  local kind = shot.kind
  if kind == 0 or kind == 7 then
    local c = beams[shot.colour]
    if c == nil then
      local r, g, b = N.paletteColour(shot.colour)
      local most, least = math.max(r, g, b), math.min(r, g, b) * .85
      c = most > 0 and {(r - least) / (most - least), (g - least) / (most - least), (b - least) / (most - least)}
      beams[shot.colour] = c
    end
    if c then return c[1], c[2], c[3] end
  end
  local c = KIND[kind] or KIND[4]
  return c[1], c[2], c[3]
end

-- From the middle of the slider on, colours drift around the rainbow, each `seed` in its own place of it.
function N.wild(r, g, b, seed)
  local part = (N.level - 40) / 60 * .75
  if part <= 0 then return r, g, b end
  local turn, cos = 2 * math.pi * (seed * .137 + N.tick * .015), math.cos
  return r + (.5 + .5 * cos(turn) - r) * part, g + (.5 + .5 * cos(turn + 2.1) - g) * part, b + (.5 + .5 * cos(turn + 4.2) - b) * part
end

-- A shot guided to its target may have that as its start. One this far from its start, and this much more a tick, left where it is.
local NEAR, NEAR_TICK = 40, 30
local groups = {}         -- [spawn tick and weapon] = the tick at which shots of that tick and weapon were first seen
local fired, firedCount = {}, 0

-- The shots first seen in this frame, and their number: {x, z, h (the muzzle), kind, shot}. None in a frame without a tick.
--
-- A beam's start moves along with it after a while, so it can't tell a new shot from one seen before. Shots of one weapon and
-- one spawn tick are all new in the first frame that has any of them (twin barrels too), and never after; each shot of a
-- burst has a spawn tick of its own.
function N.fired()
  local tick, steps = N.tick, N.steps
  if steps == 0 then return fired, 0 end
  if firedTick == tick then return fired, firedCount end
  firedTick, firedCount = tick, 0
  local shots, count = N.shots()
  for i = 1, count do
    local s = shots[i]
    if tick - s.tick <= steps + 1 then
      local key = s.tick << 16 | s.weapon & 0xffff
      local first = groups[key]
      if not first then
        first = tick
        groups[key] = tick
      end
      if first == tick and s.startSeen then
        firedCount = firedCount + 1
        local f = fired[firedCount] or {}
        fired[firedCount] = f
        f.x, f.z, f.h, f.kind, f.shot = s.sx, s.sz, s.sh, s.kind, s
        local near = NEAR + NEAR_TICK * (tick - s.tick)
        if not N.isBeam(s) and (math.abs(s.x - s.sx) > near or math.abs(s.z - s.sz) > near) then f.x, f.z, f.h = s.x, s.z, s.h end
      end
    end
  end
  for key in pairs(groups) do
    local age = tick - (key >> 16)
    if age > steps + 2 or age < -2 then groups[key] = nil end
  end
  return fired, firedCount
end

-- The explosions: an array of {x, z, h, size, splash, born, late, felt, picture}, which live on after the game's own picture ends.
local blasts, byId, spare = {}, {}, {}

local function track(tick, steps)
  local v, abs = N.explosions(), math.abs
  local ids, xs, hs, zs, frames, sizes, splashes, pictures = v.id, v.x, v.y, v.z, v.frame, v.size, v.splash, v.picture
  for i = 1, v.n do
    local id, x, z, frame = ids[i], xs[i], zs[i], frames[i]
    local b = byId[id]
    -- the same id with an earlier picture or far away is another explosion
    if b and (frame < b.frame or abs(x - b.x) + abs(z - b.z) > 48) then
      b.id = nil
      b = nil
    end
    if not b and #blasts < MAX_BLASTS then
      b = table.remove(spare) or {}
      b.id, b.size, b.splash, b.picture = id, 0, splashes[i], pictures and pictures[i]
      b.papers = false                 -- 86_slop101.lua has thrown its confetti
      b.own, b.thrown = false, false   -- thrown: 70_wreckage.lua has made its earth fly
      b.felt = 0                       -- the size that 60_shake.lua has shaken for
      b.born = tick - frame * FRAME_TICKS
      b.late = frame > 2 + steps     -- it came into sight after its start: no shockwave
      byId[id] = b
      blasts[#blasts + 1] = b
    end
    if b then
      b.x, b.z, b.h, b.frame, b.seen = x, z, hs[i], frame, tick
      if sizes[i] > b.size then b.size = sizes[i] end
    end
  end
  for i = #blasts, 1, -1 do
    local b = blasts[i]
    -- out of sight it is kept for as long as its light and rings last
    local unseen = tick - b.seen
    if unseen > math.min(60, 12 + b.size * .2) or unseen > 0 and #blasts > CROWDED or unseen < 0 then
      if b.id then byId[b.id] = nil end
      blasts[i] = blasts[#blasts]
      blasts[#blasts] = nil
      spare[#spare + 1] = b
    end
  end
end

-- Adds an explosion of the mod's own, which then has the rings, the light and the shake of a real one of that size.
function N.addBlast(x, z, h, size, splash)
  local tick, floor = N.tick, math.floor
  x, z, h, size = floor(x), floor(z), floor(h), floor(size)      -- as btm's own are
  blasts[#blasts + 1] = {x = x, z = z, h = h, size = size, splash = splash, born = tick, seen = tick, frame = 0, felt = 0, late = false,
    own = true}
end

-- For "draw": where each explosion is on the screen, as sx and sy, and how many pixels outside the view that is, as off. So one far
-- away costs a script no more than a look at it.
function N.placeBlasts()
  local all, max = N.blasts(), math.max
  for i = 1, #all do
    local b = all[i]
    local x, y = ox + b.x, oy + b.z - b.h / 2
    b.sx, b.sy, b.off = x, y, max(0, left - x, x - right, top - y, y - bottom)
  end
end

function N.blasts()
  if blastTick ~= N.tick then
    blastTick = N.tick
    track(N.tick, N.steps)
  end
  return blasts
end
