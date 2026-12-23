-- What the other scripts share, and the mod's only calls of Client.on.
--
-- A mod's scripts run in one Lua state, in name order, and a second Client.on for a name would replace the first. So each
-- script gives its functions here with Nano.on, and they are called in that order. This script is always on.
if not (Fx and Fx.lights) then error("Total Slopification needs a btm whose client scripts have Fx and its batch calls", 0) end

local MAX_QUEUE = 1500    -- lights considered in a frame; 90_lights.lua shows the best of them
local MAX_BLASTS = 600    -- the game keeps 300 at once, and their light and rings live on for a while
local CROWDED = 400       -- with more than this, one goes as soon as its picture does
local FRAME_TICKS = 2     -- about how long an explosion's picture shows, to guess the age of one that came into sight late
local MOST_STEPS = 15     -- after a longer gap (a covered view), what happened in it is not made up for
local FAILURES = 3        -- errors after which a function is off for the match; btm drops a mod at its 20th uncaught one
local LEVELS = 64         -- the steps of Nano.cut
local MARGIN = 128        -- pixels around the view that are built too

Nano = {
  tick = -1,              -- the view's tick; all effects are functions of it, so that a paused game stands still
  steps = 0,              -- ticks since the frame before, 0 while paused
  lights = 0,             -- the lights queued in this frame, in the columns lx, ly, ...; lh is the height on the map
  lx = {}, ly = {}, lh = {}, lr = {}, lred = {}, lgreen = {}, lblue = {}, lpeak = {}, lweight = {},
  off = {},               -- [name] = true: the player switched this effect off
}
local N = Nano
local left, top, right, bottom, ox, oy = 0, 0, 0, 0, 0, 0
local hooks = {frame = {}, build = {}, draw = {}, drawscreen = {}, input = {}}
local blastTick, firedTick

-- Registers a function for a callback. For "frame" and "draw" the name is that of an effect, which Nano.off switches.
--
-- "frame" is for the work of a tick, and "build" for long lists: both run in btm's "frame" callback, which has an instruction
-- limit of its own. "draw" then only has to shift a list and hand it to Fx, which can be asked nowhere else.
function N.on(hook, name, fn)
  local list = hooks[hook]
  list[#list + 1] = {name = name, fn = fn, failures = 0}
end

-- Whether an effect's script is loaded and hasn't failed.
function N.works(name)
  for _, e in ipairs(hooks.draw) do
    if e.name == name then return e.failures < FAILURES end
  end
  return false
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

-- The view: the rectangle that is seen, and what Nano.screen adds to a map position.
local function look(x, y, width, height, addX, addY)
  left, top, right, bottom = x, y, x + width, y + height
  ox, oy = addX, addY
end

Client.on("frame", function()
  local tick = Client.tick()
  N.steps = N.tick < 0 and 0 or math.max(0, math.min(MOST_STEPS, tick - N.tick))
  N.tick = tick
  N.newFrame()
  if N.steps > 0 then call("frame") end
  local ui = UI.state()
  if ui.covered then return end
  -- The view may still scroll before it is drawn. So lists are built in flat map positions, for a little more than the view.
  N.scrollX, N.scrollY = ui.scrollX, ui.scrollZ
  look(ui.scrollX - MARGIN, ui.scrollZ - MARGIN, ui.viewW + 2 * MARGIN, ui.viewH + 2 * MARGIN, 0, 0)
  N.left, N.top, N.width, N.height = left, top, right - left, bottom - top
  call("build")
end)
Client.on("draw", function()
  local ui = UI.state()
  if ui.covered then return end
  N.lights = 0
  look(ui.viewX, ui.viewY, ui.viewW, ui.viewH, ui.viewX - ui.scrollX, ui.viewY - ui.scrollZ)
  N.left, N.top, N.width, N.height = left, top, ui.viewW, ui.viewH
  call("draw")
end)
Client.on("drawscreen", function() call("drawscreen") end)
Client.on("input", function(event) return call("input", event) end)

-- A map position on the screen. Not UI.toScreen, which rounds down: the effects are smoother without.
function N.screen(x, z, h) return ox + x, oy + z - h / 2 end

-- Whether a circle on the screen touches the battle view.
function N.visible(x, y, r) return x + r > left and x - r < right and y + r > top and y - r < bottom end

-- A steady "random" number from 0 to 1 for two integers: flicker that changes by tick and stops in a pause.
function N.noise(a, b)
  local n = (a * 374761393 + b * 668265263) & 0xffffffff
  n = ((n ~ (n >> 13)) * 1274126177) & 0xffffffff
  return ((n ~ (n >> 16)) & 0xffff) / 65535
end

-- Whether a list made in "build" must be made again: `every` ticks have passed, or the view or the level has changed. If so,
-- it is taken to be made now, in flat map positions.
function N.stale(list, every)
  local age = N.tick - (list.tick or -1000)
  if age >= 0 and age < every and list.level == N.level and math.abs(N.scrollX - list.x) + math.abs(N.scrollY - list.y) < MARGIN / 2 then
    return false
  end
  list.tick, list.level, list.x, list.y, list.ox, list.oy = N.tick, N.level, N.scrollX, N.scrollY, 0, 0
  return true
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

-- Queues a light, in screen pixels, at height `h` of the map, from which the models around it are lit. 90_lights.lua dims
-- crowded ones and hands them to Fx. `weight` is for those of a beam, which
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
function N.colour(shot)
  if N.isBeam(shot) then
    local r, g, b = N.paletteColour(shot.colour)
    local most, least = math.max(r, g, b), math.min(r, g, b) * .85
    if most > 0 then return (r - least) / (most - least), (g - least) / (most - least), (b - least) / (most - least) end
  end
  local c = KIND[shot.kind] or KIND[4]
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

-- The explosions: an array of {x, z, h, size, splash, born, late, felt}, which live on after the game's own picture ends.
local blasts, byId, spare = {}, {}, {}

local function track(tick, steps)
  local seen, n = N.readExplosions()
  for i = 1, n do
    local e = seen[i]
    local b = byId[e.id]
    -- the same id with an earlier picture or far away is another explosion
    if b and (e.frame < b.frame or math.abs(e.x - b.x) + math.abs(e.z - b.z) > 48) then
      b.id = nil
      b = nil
    end
    if not b and #blasts < MAX_BLASTS then
      b = table.remove(spare) or {}
      b.id, b.size, b.splash = e.id, 0, e.splash
      b.felt = 0                       -- the size that 60_shake.lua has shaken for
      b.born = tick - e.frame * FRAME_TICKS
      b.late = e.frame > 2 + steps     -- it came into sight after its start: no shockwave
      byId[e.id] = b
      blasts[#blasts + 1] = b
    end
    if b then
      b.x, b.z, b.h, b.frame, b.seen = e.x, e.z, e.h, e.frame, tick
      b.size = math.max(b.size, e.size)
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

function N.blasts()
  if blastTick ~= N.tick then
    blastTick = N.tick
    track(N.tick, N.steps)
  end
  return blasts
end
