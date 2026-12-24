-- Tracks: land units leave footprints, the marks of two treads, or of wheels on the ground.
--
-- Only what the player sees makes marks, by the way it moves from tick to tick; a unit seen again later begins anew. The marks
-- then stay, in map positions, till they fade. They are a ring of MAX_MARKS places, the oldest giving way, and each square of
-- the map has its own in a chain, newest first, so that a frame looks only at the squares in view.
if not Paint.marks then return end

local MAX_MARKS = 16000
local MAX_DRAWN = 4000    -- in a frame, of the 8192 there may be: with more in view the oldest of each square are left out
local SQUARE = 256        -- pixels
local REBUILD = 4         -- ticks between two looks for the marks in view
local STRAIGHT, BEND = 28, 12       -- pixels between the marks of treads, going straight and in a bend
local TURN = .5           -- the cosine of a turn too sharp to be driven: the marks begin anew
local LOST = 48           -- pixels in a tick that are no way driven
local LIFTED = 14         -- pixels over the ground: carried, or falling
local FORGET = 32         -- ticks between two looks for units that are gone

-- The marks' columns: two ends in flat map positions (z less half the height, as they are seen), and how they look.
local AX, AY, BX, BY, Look, When, Before = {}, {}, {}, {}, {}, {}, {}      -- Before: the next older of its square
local count, at = 0, 0
local squares = {}        -- [number] = {last (the newest's place in the ring), count}
local walkers = {}        -- by unit
local last                -- the tick before

local function squareOf(m)
  return ((AY[m] + BY[m]) / 2 // SQUARE + 8) * 4096 + (AX[m] + BX[m]) / 2 // SQUARE + 8
end

local looks = setmetatable({}, {__index = function(all, key)
  local kind, half = key:match("^(%a+)(.+)$")
  local look = {kind = kind, half = tonumber(half)}
  all[key] = look
  return look
end})

local function mark(kind, ax, ay, bx, by, half, phase, tick)
  at = at % MAX_MARKS + 1
  if count < MAX_MARKS then
    count = count + 1
  else
    -- the oldest of all is the oldest of its square: the end of the chain, which its count cuts off
    local number = squareOf(at)
    local q = squares[number]
    q.count = q.count - 1
    if q.count == 0 then squares[number] = nil end
  end
  AX[at], AY[at], BX[at], BY[at], Look[at], When[at] = ax, ay, bx, by, looks[kind .. half], tick << 12 | phase // 1 & 0xfff
  local number = squareOf(at)
  local q = squares[number]
  if not q then
    q = {last = 0, count = 0}
    squares[number] = q
  end
  Before[at] = q.last
  q.last, q.count = at, q.count + 1
end

local function follow(w, type, c, x, y, z, tick)
  local fresh = w.type ~= type or math.abs(x - w.sx) + math.abs(z - w.sz) > LOST * math.max(1, tick - w.seen)
  w.sx, w.sz, w.seen = x, z, tick
  local dx, dz = x - (w.x or x), z - (w.z or z)
  local d = math.sqrt(dx * dx + dz * dz)
  if fresh or not w.x then
    w.type, w.x, w.z, w.y, w.nx, w.way, w.side = type, x, z, y, nil, 0, 1
    return
  end
  local foot = c.kind == "foot"
  local stride = foot and math.max(9, math.min(24, c.length * .4)) or BEND
  if d < stride then return end
  dx, dz = dx / d, dz / d
  local bend = w.nx and -dz * w.nx + dx * w.nz or 1            -- the cosine of the turn since the mark before
  if not foot and bend > .99 and d < STRAIGHT then return end

  local ground = Slopify.ground(x, z)
  local dry = ground and ground >= Slopify.sea and math.abs(y - ground) < LIFTED
  local nx, nz = -dz, dx
  if dry then
    if foot then
      local long, off = math.max(3, c.width * .16), c.width * .22 * w.side
      local fx, fy = x + nx * off, z + nz * off - y / 2
      mark("foot", fx - dx * long, fy - dz * long, fx + dx * long, fy + dz * long, long * .55, w.side > 0 and 1 or 0, tick)
      w.side = -w.side
    elseif w.dry and bend > TURN then
      local off, half = c.width * .36, c.kind == "tread" and math.max(2.5, c.width * .11) or math.max(1.5, c.width * .055)
      local px, pz = w.nx or nx, w.nz or nz
      local ay, by = w.z - w.y / 2, z - y / 2
      for side = -off, off, 2 * off do
        mark(c.kind, w.x + px * side, ay + pz * side, x + nx * side, by + nz * side, half, w.way, tick)
      end
    end
  end
  w.x, w.z, w.y, w.nx, w.nz, w.dry, w.way = x, z, y, nx, nz, dry, (w.way + d) % 4096
end

Slopify.on("frame", "tracks", function()
  local tick, before = Slopify.tick, last
  last = tick
  local v, class = Slopify.units(), Slopify.class
  local ids, types, xs, ys, zs, building = v.id, v.type, v.x, v.y, v.z, v.building
  for i = 1, v.n do
    local id, x, z = ids[i], xs[i], zs[i]
    local w = walkers[id]
    -- most stand still, or are no land units
    if w and w.sx == x and w.sz == z and w.type == types[i] and w.seen == before then
      w.seen = tick
    else
      local type = types[i]
      local c = class(type)
      if c and c.kind ~= "boat" and not building[i] then
        if not w or w.seen ~= before then
          w = {sx = x, sz = z, seen = tick}
          walkers[id] = w
        end
        follow(w, type, c, x, ys[i], z, tick)
      end
    end
  end
  if tick % FORGET == 0 then
    for id, w in pairs(walkers) do
      if w.seen ~= tick then walkers[id] = nil end
    end
  end
end)

-- The marks in view, as Paint.marks takes them: a list for each kind, whose columns are the ends a and b, half, phase and alpha.
local seen, list, shown = {}, {}, {}
for _, kind in ipairs {"foot", "tread", "wheel"} do shown[kind] = {n = 0, {}, {}, {}, {}, {}, {}, {}} end

Slopify.on("build2", "tracks", function()
  if not Slopify.stale(list, REBUILD, 1, true) then return end
  local tick, life = Slopify.tick, Slop(900, 5400)                -- 30 seconds to 3 minutes
  local strong, wide = Slop(.75, 1), Slop(1, 1.35)
  local total, n = 0, 0
  for row = Slopify.top // SQUARE, (Slopify.top + Slopify.height) // SQUARE do
    for column = Slopify.left // SQUARE, (Slopify.left + Slopify.width) // SQUARE do
      local q = squares[(row + 8) * 4096 + column + 8]
      if q then
        n = n + 1
        seen[n] = q
        total = total + q.count
      end
    end
  end
  local part = total > MAX_DRAWN and MAX_DRAWN / total or 1
  for _, s in pairs(shown) do s.n = 0 end
  local ax, ay, bx, by, look, when, before = AX, AY, BX, BY, Look, When, Before
  local kind, s, count, half
  local s1, s2, s3, s4, s5, s6, s7
  for i = 1, n do
    local q = seen[i]
    local m, most = q.last, math.floor(q.count * part)
    -- the last quarter of those that are shown fades out, when not all are
    local soft = part < 1 and most * .25 or 0
    for k = 0, most - 1 do
      local fade = 1 - (tick - (when[m] >> 12)) / life
      if fade <= 0 then break end                              -- the rest are older
      if most - k < soft then fade = fade * (most - k) / soft end
      if look[m] ~= kind then
        if s then s.n = count end
        kind = look[m]
        s, half = shown[kind.kind], kind.half * wide
        count = s.n
        s1, s2, s3, s4, s5, s6, s7 = s[1], s[2], s[3], s[4], s[5], s[6], s[7]
      end
      count = count + 1
      s1[count], s2[count], s3[count], s4[count] = ax[m], ay[m], bx[m], by[m]
      s5[count], s6[count], s7[count] = half, when[m] & 0xfff, math.min(1, strong * fade ^ .7)
      m = before[m]
    end
  end
  if s then s.n = count end
end)

Slopify.on("draw", "tracks", function()
  local ox, oy = list.ox, list.oy
  for kind, s in pairs(shown) do
    if s.n > 0 then
      list.ox, list.oy = ox, oy                                -- each kind's list is shifted from the same place
      Slopify.shift(list, s.n, s[1], s[2], s[3], s[4])
      Paint.marks(kind, s[1], s[2], s[3], s[4], s[5], s[6], s[7], Slopify.room("marks", s.n))
    end
  end
end)
