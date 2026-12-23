-- Tests the scripts with a fake btm, from the repository's folder: lua tools/test.lua (Lua 5.4)
-- It holds the scripts to the sandbox's libraries, to the limits of a frame, and to btm's instruction limit and arena.
--
-- The tests run in parts, each a Lua of its own, all at once. `lua tools/test.lua N` runs part N alone, here.
local FILES = {"00_common", "01_scene", "02_slop", "10_flares", "20_shockwaves", "30_glow", "40_water", "50_wakes", "60_shake", "62_smoke",
  "64_tracks", "66_shadows", "80_panel", "90_lights"}
local FAMILIES = {"10_flares", "20_shockwaves", "30_glow", "40_water", "50_wakes", "60_shake", "62_smoke", "64_tracks", "66_shadows"}
local NAMES = {"flares", "shockwaves", "glow", "water", "wakes", "shake", "smoke", "tracks", "shadows"}
local ALWAYS = {"00_common", "01_scene", "02_slop", "80_panel", "90_lights"}
local KINDS = {"light", "ring", "wake", "puff", "mark"}
local LIMIT = {light = 1024, ring = 64, wake = 4096, puff = 2048, mark = 8192}
local MAX_FIRINGS = 1000        -- of a count hook of period 1000, in one callback
local ARENA = 16 * 1024         -- KiB
local SEA = 60
local PART = tonumber((...))

local peak = {firings = 0, memory = 0, light = 0, ring = 0, wake = 0, puff = 0, mark = 0}

local function finite(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if not (type(v) == "number" and v == v and math.abs(v) < 1e6) then error("argument " .. i .. " is no sane number: " .. tostring(v)) end
  end
end

local counted = true            -- whether instructions are counted, which takes longer than running them
local function limited(what, f, ...)
  if not counted then return f(...) end
  local firings = 0
  debug.sethook(function()
    firings = firings + 1
    if firings >= MAX_FIRINGS then error("instruction limit reached in " .. what) end
  end, "", 1000)
  local ok, e = xpcall(f, debug.traceback, ...)
  debug.sethook()
  local answer = e
  peak.firings = math.max(peak.firings, firings)
  if not ok then error(what .. ": " .. e, 0) end
  return answer
end

-- One client's Lua state. `off` is a set of scripts not loaded, and may have `lava`, `saved` (what btm kept), `old` (a btm without
-- Fx.shake and Client.save) and `settings`, {slopification, panel_key}.
local function client(off)
  off = off or {}
  local c = {shots = {}, explosions = {}, boats = {}, covered = false, logged = {}, now = 0, clock = 0, saved = off.saved, saves = 0,
    callbacks = {}, width = 1920, height = 1080}
  local env = {}
  for _, k in ipairs {"assert", "collectgarbage", "error", "getmetatable", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget",
    "rawlen", "rawset", "select", "setmetatable", "tonumber", "tostring", "type", "xpcall", "coroutine", "table", "string", "math", "utf8"} do
    env[k] = _G[k]
  end
  env._G = env
  local camera = {1000, 1000}
  env.Client = {
    on = function(name, f)
      assert(name == "frame" or name == "draw" or name == "drawscreen" or name == "input", "Client.on " .. name)
      assert(not c.callbacks[name], "a second Client.on replaces the first")
      c.callbacks[name] = f
    end,
    setting = function(n)
      local s = off.settings or {}
      return ({1, 1, 1, 1, 1, 1, 1, 1, 1, s[1] or 50, s[2] or 0})[n]
    end,
    time = function() return c.clock end,
    save = not off.old and function(text)
      assert(type(text) == "string" and #text <= 4096)
      c.saved, c.saves = text, c.saves + 1
    end or nil,
    saved = not off.old and function() return c.saved end or nil,
    tick = function() return c.now end,
    log = function(text) c.logged[#c.logged + 1] = text end,
  }
  env.UI = {state = function()
    return {viewX = 128, viewY = 32, viewW = c.width - 128, viewH = c.height - 64, screenW = c.width, screenH = c.height,
      scrollX = camera[1], scrollZ = camera[2], covered = c.covered, dialog = c.dialog or false, typing = c.typing or false}
  end}
  -- These run under the instruction count, where btm's own functions wouldn't, so they only note the call: `check` looks after it.
  env.Fx = {
    ring = function(...) local l = c.frame.ring l[#l + 1] = {...} end,
    glow = function(strength, radius) c.frame.glow, c.frame.glowRadius = strength, radius end,
    water = function(t) c.frame.water = t end,
    shadows = not off.old and function(...) c.frame.shadows = {...} end or nil,
    shake = not off.old and function(...) c.frame.shake = {...} end or nil,
  }
  -- The batch calls: lists, or one number for all, and how many of them count. Looked at after the frame.
  local calls = {}
  local function batch(kind, arguments, first)
    return function(...)
      local call = {kind = kind, first = first and (...), n = select(arguments + (first and 2 or 1), ...)}
      for i = 1, arguments do call[i] = select(i + (first and 1 or 0), ...) end
      calls[#calls + 1] = call
    end
  end
  env.Fx.lights, env.Fx.wakes = batch("light", 7), batch("wake", 10)
  if not off.old then env.Fx.puffs, env.Fx.marks = batch("puff", 9), batch("mark", 7, true) end

  -- The range of each argument.
  local PLACE, SIZE, PART, ANY = {-1e6, 1e6}, {1e-9, 1e6}, {0, 1}, {0, 1e6}
  local RANGES = {
    light = {PLACE, PLACE, SIZE, ANY, ANY, ANY, ANY},
    ring = {PLACE, PLACE, SIZE, SIZE, ANY},
    wake = {PLACE, PLACE, PLACE, PLACE, SIZE, SIZE, PART, PART, PART, PART},
    puff = {PLACE, PLACE, ANY, SIZE, PART, PART, PART, PART, ANY},
    mark = {PLACE, PLACE, PLACE, PLACE, SIZE, ANY, PART},
  }
  local function within(kind, i, v, range)
    if not (type(v) == "number" and v >= range[1] and v <= range[2]) then error(kind .. ": argument " .. i .. " is " .. tostring(v)) end
  end

  -- Holds what the frame asked for to the limits and ranges, and makes a row of each entry if `rows`.
  local function check(f, rows)
    local count = {light = 0, ring = #f.ring, wake = 0, puff = 0, mark = 0}
    for _, p in ipairs(f.ring) do
      assert(#p == 5)
      for i, range in ipairs(RANGES.ring) do within("ring", i, p[i], range) end
    end
    for _, call in ipairs(calls) do
      local kind, n = call.kind, call.n
      assert(math.type(n) == "integer" and n > 0 and type(call[1]) == "table")
      if kind == "mark" then assert(call.first == "foot" or call.first == "tread" or call.first == "wheel") end
      count[kind] = count[kind] + n
      for i, range in ipairs(RANGES[kind]) do
        local list, low, high = call[i], range[1], range[2]
        if type(list) ~= "table" then list = nil within(kind, i, call[i], range) end
        for k = 1, list and n or 0 do
          local v = list[k]
          if not (v and v >= low and v <= high) then within(kind, i, v, range) end
        end
      end
      for k = 1, rows and n or 0 do
        local row = {call.first or nil}
        for i = 1, #call do row[#row + 1] = type(call[i]) == "table" and call[i][k] or call[i] end
        table.insert(f[kind], row)
      end
    end
    calls = {}
    for kind, n in pairs(count) do
      assert(n <= LIMIT[kind], "too many of " .. kind)
      peak[kind] = math.max(peak[kind], n)
    end
    if f.shadows then finite(f.shadows[1], f.shadows[2]) assert(#f.shadows == 3 and type(f.shadows[3]) == "boolean") end
    if f.glow then finite(f.glow, f.glowRadius) end
    if f.shake then
      finite(table.unpack(f.shake))
      local x, y, angle = table.unpack(f.shake)
      assert(math.abs(x) <= 96 and math.abs(y) <= 96 and math.abs(angle) <= .2, "too much shake")
    end
    if f.water then finite(f.water.caustics, f.water.scale, f.water.surf, f.water.reach) end
  end
  -- A column read: lists made before the frame. An unknown column is an error, and positions are whole pixels.
  local columns = {}
  local function prepare(what, rows, names)
    local all = {n = #rows}
    for column, field in pairs(names) do
      local list = {}
      for i, row in ipairs(rows) do
        local v = row[field]
        assert(v ~= nil, field)
        if math.type(v) == "float" then v = math.floor(v) end
        list[i] = v
      end
      all[column] = list
    end
    columns[what] = all
  end
  env.View = {}
  for _, what in ipairs {"projectiles", "explosions", "units"} do
    env.View[what] = function(names)
      local all = columns[what]
      local out = {n = all.n}
      for _, column in ipairs(names) do out[column] = all[column] or error("unknown column " .. column) end
      return out
    end
  end
  local ship = {mobile = true, flying = false, canHover = false, floater = true, minWaterDepth = 0, modelLength = 60, modelWidth = 24,
    modelHeight = 30, categories = {}, unitname = "ARMX", movementClass = "TANKSH2"}
  local function as(t) return setmetatable(t, {__index = ship}) end
  env.UnitDefs = {ship, as {floater = false}, as {canHover = true}, as {flying = true}, as {mobile = false}, as {floater = false, minWaterDepth = 20},
    as {floater = false, categories = {KBOT = true}}, as {floater = false, unitname = "corfav"}}     -- 2 a tank, 7 a kbot, 8 on wheels
  -- every third weapon is a big gun, one a machine gun, one the blast of a dying unit
  env.WeaponDefs = setmetatable({}, {__index = function(_, i)
    return {kind = 4, damage = ({[0] = 208, 12, 900})[i % 3], startSmoke = i % 3 < 2}
  end})
  env.Map = {
    size = function() return 512, 512, SEA end,
    lava = function() return off.lava or false end,
    height = function(x) return x < 500 and 20 or 70 end,
  }
  env.Draw = {rgb = function(i)
    assert(math.type(i) == "integer" and i >= 0 and i < 256)
    if i == 255 then return 1, 0, 0 end
    return i / 255, i / 255, i / 255
  end}
  -- What the panel draws, in a "drawscreen" callback only, must lie on the screen; text is given 8 pixels a letter, 9 when large.
  local function on_screen(...)
    assert(c.screen, "drawn outside drawscreen")
    for i, v in ipairs {...} do assert(v == math.floor(v) and v >= 0 and v <= (i % 2 == 1 and c.width or c.height), "off the screen") end
  end
  local function shape(kind)
    return function(x0, y0, x1, y1, colour)
      on_screen(x0, y0, x1, y1)
      assert(x1 > x0 and y1 > y0 and colour >= 0 and colour < 256)
      c.screen[#c.screen + 1] = {kind = kind, x0 = x0, y0 = y0, x1 = x1, y1 = y1, colour = colour}
    end
  end
  env.Draw.fill, env.Draw.rect = shape("fill"), shape("rect")
  env.Draw.text = function(x, y, text, colour, font)
    local large = font == "normal"
    assert(large or font == "small")
    on_screen(x, y, x + #text * (large and 9 or 7), y + (large and 14 or 8))
    c.screen[#c.screen + 1] = {kind = "text", x0 = x, y0 = y, text = text, colour = colour}
  end
  for _, name in ipairs(FILES) do
    if not off[name] then
      local f = assert(io.open("lua/" .. name .. ".lua", "rb"))
      local chunk = assert(load(f:read("a"), "@" .. name, "t", env))
      f:close()
      limited(name .. " load", chunk)
    end
  end
  c.env = env

  function c.draw(tick, at)
    c.frame = {light = {}, ring = {}, wake = {}, puff = {}, mark = {}}
    c.now = tick
    prepare("projectiles", c.shots, {weapon = "weapon", x = "x", y = "h", z = "z", kind = "kind", startX = "sx", startY = "sh",
      startZ = "sz", startSeen = "startSeen", tick = "tick", color = "color"})
    prepare("explosions", c.explosions, {id = "id", x = "x", y = "h", z = "z", frame = "frame", size = "size", splash = "splash"})
    prepare("units", c.boats, {id = "id", type = "type", x = "x", y = "h", z = "z", heading = "heading", building = "building"})
    limited("frame", c.callbacks.frame)
    camera = at or {1000, 1000}            -- btm scrolls the view between the two
    limited("draw", c.callbacks.draw)
    check(c.frame, not c.bare)
    -- an effect's error is caught by the scripts themselves, and logged
    if not c.mayFail then assert(#c.logged == 0, c.logged[1]) end
    return c.frame
  end

  -- The screen layer: what the panel draws.
  function c.panel()
    c.screen = {}
    limited("drawscreen", c.callbacks.drawscreen)
    local drawn = c.screen
    c.screen = nil
    assert(#c.logged == 0, c.logged[1])
    return drawn
  end

  -- An input event; whether it was consumed.
  function c.input(type, x, y, more)
    local e = {type = type, x = x, y = y, shift = false, ctrl = false, alt = false}
    for k, v in pairs(more or {}) do e[k] = v end
    local answer = limited("input", c.callbacks.input, e)
    assert(#c.logged == 0, c.logged[1])
    return answer == true
  end
  return c
end

local function shot(t)
  local s = {x = 1500, z = 1500, h = 80, sx = 1500, sz = 1500, sh = 80, kind = 4, weapon = 3, tick = 0, color = -1, startSeen = true}
  for k, v in pairs(t) do s[k] = v end
  return s
end

local function same(a, b, dx, dy)
  assert((a.shake == nil) == (b.shake == nil))
  for i, v in ipairs(a.shake or {}) do assert(v == b.shake[i], "the shake differs") end
  for _, kind in ipairs(KINDS) do
    assert(#a[kind] == #b[kind], kind .. ": " .. #a[kind] .. " and " .. #b[kind])
    for i, p in ipairs(a[kind]) do
      for k, v in ipairs(p) do
        local place = kind == "mark" and k - 1 or k        -- a mark's kind comes first
        local two = kind == "wake" or kind == "mark"
        local moved = (place == 1 or two and place == 3) and dx or (place == 2 or two and place == 4) and dy or 0
        assert(v == b[kind][i][k] or math.abs(v + moved - b[kind][i][k]) < 1e-6, "one differs")
      end
    end
  end
end

local only = function(...)
  local off = {}
  for _, f in ipairs(FILES) do off[f] = true end
  for _, f in ipairs(ALWAYS) do off[f] = nil end
  for _, f in ipairs {...} do off[f] = nil end
  return client(off)
end

local parts = {{}}
local function test(name, f) table.insert(parts[#parts], {name, f}) end
-- A long test: a part of its own.
local function long(name, f)
  table.insert(parts, 1, {{name, f}})
end

test("each new shot flares once, and fades", function()
  local c = only("10_flares")
  c.draw(9)
  c.shots = {shot {tick = 10}, shot {tick = 10, sx = 1540, x = 1540}}     -- twin barrels
  local f = c.draw(10)
  assert(#f.light == 4, "two flares of two lights, not " .. #f.light)
  local last = f.light[1][4]
  for t = 11, 14 do
    c.shots[1].x = c.shots[1].x + 12
    f = c.draw(t)
    assert(#f.light == 4 and f.light[1][4] < last)
    last = f.light[1][4]
  end
  assert(#c.draw(21).light == 0)
end)

test("a flare outlives its shot, and a tick's delay doesn't lose it", function()
  local c = only("10_flares")
  c.draw(9)
  c.shots = {shot {tick = 9}}
  assert(#c.draw(10).light == 2)
  c.shots = {}
  assert(#c.draw(11).light == 2)
end)

test("a beam whose start moves flares once; a burst flares for each shot", function()
  local c = only("10_flares")
  c.draw(9)
  c.shots = {shot {kind = 0, tick = 10, color = 255}}
  c.draw(10)
  c.shots[1].sx = 1530
  assert(#c.draw(11).light == 2)
  assert(#c.draw(12).light == 2)
  c.shots[2] = shot {kind = 0, tick = 13, color = 255}
  assert(#c.draw(13).light == 4)
end)

test("a shot that comes into sight late has no flare, a bomb none, and a guided shot none at its target", function()
  local c = only("10_flares")
  c.draw(99)
  c.shots = {shot {tick = 90}, shot {tick = 100, kind = 6}}
  assert(#c.draw(100).light == 0)
  c.shots = {shot {tick = 101, startSeen = false}}
  assert(#c.draw(101).light == 0)
  c.shots = {shot {tick = 102, kind = 1, sx = 2200, sz = 1800, x = 1500, z = 1500}}
  local f = c.draw(102)
  assert(#f.light == 2 and f.light[1][1] == 128 + 500)
end)

test("skipped ticks lose no flare", function()
  local c = only("10_flares")
  c.draw(10)
  c.shots = {shot {tick = 13}}
  assert(#c.draw(20).light == 2)
end)

test("explosions make rings by size, once", function()
  local c = only("20_shockwaves")
  c.env.Nano.setLevel(0)
  c.draw(9)
  c.explosions = {{id = 1, x = 1500, z = 1500, h = 80, frame = 0, size = 20, splash = false},
    {id = 2, x = 1600, z = 1500, h = 80, frame = 0, size = 100, splash = false},
    {id = 3, x = 1700, z = 1500, h = 80, frame = 12, size = 100, splash = false}}
  c.draw(10)
  local f = c.draw(11)
  assert(#f.ring == 1)
  local radius = f.ring[1][3]
  c.explosions[2].frame = 1
  assert(c.draw(13).ring[1][3] > radius)
  c.explosions = {}
  assert(#c.draw(14).ring == 1, "the ring outlives the picture")
  assert(#c.draw(60).ring == 0)
  c.explosions = {{id = 2, x = 1600, z = 1500, h = 80, frame = 0, size = 300, splash = false}}
  c.draw(61)
  assert(#c.draw(67).ring == 2, "a huge one has two")
end)

test("an explosion lights what is around it, a splash of water doesn't", function()
  local c = only("30_glow")
  c.draw(9)
  c.explosions = {{id = 1, x = 1500, z = 1500, h = 80, frame = 0, size = 90, splash = true}}
  assert(#c.draw(10).light == 0)
  c.explosions[2] = {id = 2, x = 1600, z = 1500, h = 80, frame = 0, size = 90, splash = false}
  local f = c.draw(11)
  assert(#f.light == 1 and f.light[1][4] > .3 and f.glow > 0)
end)

local function sail(c, from, to, boat, step)
  local f
  for t = from, to do
    step(boat, t)
    f = c.draw(t)
  end
  return f
end

local function boat(t)
  local b = {id = 1, type = 1, x = 1400, z = 1500, h = 55, heading = 0, building = false}
  for k, v in pairs(t or {}) do b[k] = v end
  return b
end

local function middles(f)      -- the strips' middles, in map positions, by key
  local out = {}
  for i = 1, #f.wake, 3 do
    local w = f.wake[i]
    out[#out + 1] = string.format("%.3f %.3f", w[1], w[2])
  end
  return out
end

test("a trail stays on the map, and lives on after the boat stops or is gone", function()
  local c = only("50_wakes")
  local b = boat()
  c.boats = {b}
  c.draw(0)
  local east = function(o) o.x = o.x + 2 end
  local f1 = sail(c, 1, 100, b, east)
  assert(#f1.wake > 20, #f1.wake)
  local before = middles(f1)
  local f2 = sail(c, 101, 120, b, function() end)
  local at = {}
  for _, m in ipairs(middles(f2)) do at[m] = true end
  for i, m in ipairs(before) do assert(at[m], "sample " .. i .. " moved: " .. m) end
  c.boats = {}
  assert(#c.draw(150).wake > 0, "lives on")
  assert(#c.draw(400).wake == 0, "ends")
end)

test("the bow waves spread to both sides, strongest at the boat", function()
  local c = only("50_wakes")
  local b = boat()
  c.boats = {b}
  c.draw(0)
  local f = sail(c, 1, 120, b, function(o) o.x = o.x + 2 end)
  local n = #f.wake
  local oldest, newest = math.abs(f.wake[2][2] - f.wake[3][2]), math.abs(f.wake[n - 1][4] - f.wake[n][4])
  assert(oldest > newest * 2, "V: " .. oldest .. " " .. newest)
  assert(f.wake[2][7] < f.wake[n - 1][8], "height")
  assert(f.wake[2][5] > f.wake[n - 1][6], "half width")
end)

test("a boat that goes out of sight and comes back elsewhere draws no line between", function()
  local c = only("50_wakes")
  local b = boat()
  c.boats = {b}
  c.draw(0)
  sail(c, 1, 60, b, function(o) o.x = o.x + 2 end)
  c.boats = {}
  c.draw(61)
  b.x, b.z = 2300, 1900
  c.boats = {b}
  local f = sail(c, 90, 110, b, function(o) o.x = o.x + 2 end)
  for _, w in ipairs(f.wake) do assert(math.abs(w[1] - w[3]) + math.abs(w[2] - w[4]) < 80, "a long piece") end
  -- and one that waits before it sets off again isn't joined to its old waves
  sail(c, 111, 170, b, function() end)
  f = sail(c, 171, 200, b, function(o) o.x = o.x + 2 end)
  for _, w in ipairs(f.wake) do assert(math.abs(w[2] - w[4]) < 30, "a wave joined askew: " .. table.concat(w, " ")) end
end)

test("lava has no water and no wakes", function()
  local east = function(o) o.x = o.x + 2 end
  for _, lava in ipairs {true, false} do
    local c = client {lava = lava}
    c.boats = {boat()}
    c.draw(0)
    local f = sail(c, 1, 60, c.boats[1], east)
    assert((#f.wake == 0) == lava and (f.water == nil) == lava)
  end
end)

test("only boats leave a wake", function()
  for type, wanted in ipairs {true, false, false, false, false, true} do
    local c = only("50_wakes")
    c.boats = {boat {type = type}}
    c.draw(0)
    local f = sail(c, 1, 60, c.boats[1], function(o) o.x = o.x + 2 end)
    assert((#f.wake > 0) == wanted, "type " .. type)
  end
  -- a submarine down deep
  local c = only("50_wakes")
  c.boats = {boat {type = 6, h = 15}}
  c.draw(0)
  assert(#sail(c, 1, 60, c.boats[1], function(o) o.x = o.x + 2 end).wake == 0)
end)

test("a covered view draws nothing, and nothing bursts out after it", function()
  local c = client()
  c.draw(9)
  c.covered = true
  c.shots = {shot {tick = 12}, shot {tick = 50}}
  for t = 10, 300 do
    local f = c.draw(t)
    assert(#f.light == 0 and not f.water and not f.glow)
  end
  c.covered = false
  local f = c.draw(301)
  assert(#f.light == 2 and #f.ring == 0 and not f.shake, "only the shots' own lights")
end)

test("an effect that fails is switched off alone", function()
  local c = client()
  c.mayFail = true
  c.env.Fx.glow = function() error("broken") end
  for t = 1, 50 do assert(c.draw(t).water) end
  assert(#c.logged == 3 and c.logged[3]:find("glow is off"), c.logged[3])
end)

local function walk(c, from, to, unit, dx, dz)
  local f
  for t = from, to do
    unit.x, unit.z = unit.x + dx, unit.z + dz
    f = c.draw(t)
  end
  return f
end
local function land(t)
  t.h = t.h or 70
  return boat(t)
end

-- A battle beyond what the game can hold: 300 shots, 300 explosions, 100 boats and 200 land units, all on the screen.
local function battle(c, t)
  local random = math.random
  if not c.all then
    c.all = {}
    for i = 1, 100 do
      c.all[i] = boat {id = i, x = 1100 + i % 10 * 170, z = 1100 + i // 10 * 95, speed = 1 + i % 5, turn = i}
    end
    for i = 101, 300 do
      c.all[i] = land {id = i, type = i % 3 == 0 and 7 or i % 3 == 1 and 8 or 2, x = 1050 + i % 20 * 85, z = 1050 + i // 20 * 60, speed = .7 + i % 4 * .5,
        turn = i}
    end
    c.next = 0
  end
  c.boats = c.all
  for _, b in ipairs(c.all) do
    local a = b.turn + t * .02
    b.x, b.z = b.x + math.cos(a) * b.speed, b.z + math.sin(a) * b.speed
  end
  for i = #c.shots, 1, -1 do
    local s = c.shots[i]
    s.x, s.z = s.x + 9, s.z + 3
    if t - s.tick > 25 then table.remove(c.shots, i) end
  end
  for _ = 1, math.min(14, 300 - #c.shots) do
    local x, z = random(1000, 2700), random(1000, 2000)
    c.shots[#c.shots + 1] = shot {tick = t, x = x, z = z, sx = x, sz = z, kind = random(0, 7), weapon = random(0, 255), color = random(-1, 255)}
  end
  for i = #c.explosions, 1, -1 do
    local e = c.explosions[i]
    e.frame = e.frame + 1
    if e.frame > 20 then table.remove(c.explosions, i) end
  end
  for _ = 1, math.min(15, 300 - #c.explosions) do
    c.next = c.next + 1
    c.explosions[#c.explosions + 1] = {id = c.next, x = random(1000, 2700), z = random(1000, 2000), h = 80, frame = 0, size = random(0, 400),
      splash = random(0, 3) == 0}
  end
end

test("a paused game stands still, and only shifts when the view scrolls", function()
  local c = client()
  for t = 1, 200 do battle(c, t) c.draw(t) end
  local a, b = c.draw(200), c.draw(200)
  assert(#a.light > 100 and #a.ring > 10 and #a.wake > 500, #a.light .. " " .. #a.ring .. " " .. #a.wake)
  assert(a.shake and a.shake[1] ~= 0 and a.shake[3] ~= 0)
  same(a, b)
  c = only("50_wakes")
  local o = boat {x = 1900}
  c.boats = {o}
  c.draw(0)
  a = sail(c, 1, 100, o, function(v) v.x = v.x + 1 end)
  same(a, c.draw(100, {1100, 1040}), -100, -40)
end)

-- The light at a place, with the falloff the effects pass is taken to have.
local function brightness(f, x, y)
  local sum = 0
  for _, l in ipairs(f.light) do
    local d = math.sqrt((l[1] - x) ^ 2 + (l[2] - y) ^ 2) / l[3]
    if d < 1 then sum = sum + math.max(l[4], l[5], l[6]) * (1 - d) ^ 2 end
  end
  return sum
end

test("200 lasers in one place are not a whiteout", function()
  for level, limit in pairs {[0] = 2.5, [50] = 3.5, [100] = 5} do
    local c = client()
    c.env.Nano.setLevel(level)
    c.draw(9)
    for i = 1, 200 do
      c.shots[i] = shot {kind = 0, tick = 10, weapon = i, sx = 1500 + i % 20, sz = 1500 + i // 20, x = 1650 + i % 20, z = 1500 + i // 20, color = 255}
    end
    local f, most = c.draw(10), 0
    for x = 600, 860, 10 do most = math.max(most, brightness(f, x, 502)) end
    assert(most < limit and most > .3, level .. ": " .. most)
  end
end)

test("a beam is one line of light in its own colour, brighter at its ends", function()
  for _, level in ipairs {0, 50, 100} do
    local c = only("30_glow")
    c.env.Nano.setLevel(level)
    c.draw(9)
    c.shots = {shot {kind = 0, tick = 5, sx = 1300, x = 1700, color = 255}}
    local f = c.draw(10)
    local least, most = math.huge, 0
    for x = 520, 740 do
      local b = brightness(f, x, 492)
      least, most = math.min(least, b), math.max(most, b)
    end
    assert(least > .5 and least / most > .9, "beads: " .. least .. " to " .. most)
    assert(brightness(f, 428, 492) > most * .9 and brightness(f, 828, 492) > most * .9, "the ends")
    for _, l in ipairs(f.light) do assert(l[4] > 4 * l[5] and l[4] > 4 * l[6], "red") end
  end
end)

test("in a crowd every beam keeps its lights, evenly", function()
  local c = client()
  c.env.Nano.setLevel(100)
  c.draw(9)
  for i = 1, 300 do
    local x, z = 1000 + i % 20 * 85, 1100 + i // 20 * 60
    c.shots[i] = shot {kind = i % 2 * 7, tick = 5, weapon = i, sx = x, sz = z, x = x + 80, z = z + 20, color = 255}
    c.explosions[i] = {id = i, x = x, z = z, h = 80, frame = 0, size = 200, splash = false}
  end
  local f = c.draw(10)
  local at = {}
  for _, l in ipairs(f.light) do at[l[1] .. " " .. l[2]] = true end
  for i, s in ipairs(c.shots) do
    assert(at[128.0 + s.sx - 1000 .. " " .. 32 + s.sz - 40.0 - 1000] and at[128.0 + s.x - 1000 .. " " .. 32 + s.z - 40.0 - 1000], "beam " .. i)
  end
end)

test("the more slop, the more of everything", function()
  local before
  for _, level in ipairs {0, 50, 100} do
    local c = client()
    c.env.Nano.setLevel(level)
    c.draw(0)
    c.boats = {boat()}
    sail(c, 1, 100, c.boats[1], function(o) o.x = o.x + 2 end)
    c.shots = {shot {tick = 101}, shot {tick = 101, kind = 1, weapon = 4, x = 1700, sx = 1700}, shot {tick = 101, kind = 3, weapon = 5, x = 1200, sx = 1200}}
    c.explosions = {{id = 1, x = 1700, z = 1700, h = 80, frame = 0, size = 150, splash = false}}
    local first = c.draw(101)
    local f = c.draw(107)
    local rings = #first.ring + #f.ring
    for t = 108, 125 do rings = rings + #c.draw(t).ring end
    local now = {bloom = first.glow, spread = first.glowRadius, radius = first.light[1][3], bright = first.light[1][4],
      rings = rings, bend = f.ring[1][5], foam = f.wake[1][5], caustics = f.water.caustics, dense = -f.water.scale, surf = f.water.reach}
    if before then
      for k, v in pairs(now) do assert(v > before[k], k .. " at " .. level .. ": " .. before[k] .. " to " .. v) end
    end
    before = now
  end
end)

-- An explosion of a size at a place of the map, and the shake it gives: the most of x or y and of the angle, and the frames.
local function quake(level, size, x, z)
  local c = only("60_shake")
  c.env.Nano.setLevel(level)
  c.draw(9)
  c.explosions = {{id = 1, x = x or 1896, z = z or 1548, h = 80, frame = 0, size = size, splash = false}}
  local pixels, angle, frames = 0, 0, {}
  for t = 10, 200 do
    local s = c.draw(t).shake
    frames[t - 9] = s or false
    if s then pixels, angle = math.max(pixels, math.abs(s[1]), math.abs(s[2])), math.max(angle, math.abs(s[3])) end
    if t == 20 then c.explosions = {} end
  end
  return pixels, math.deg(angle), frames
end

test("an explosion shakes by its size, its place and the level, and it settles", function()
  local p0, a0, f0 = quake(0, 500)
  local p100, a100, f100 = quake(100, 500)
  assert(p0 > 1.2 and p0 <= 6 and a0 > .1 and a0 <= .6, p0 .. " " .. a0)
  assert(p100 > 25 and p100 <= 70 and a100 > 3 and a100 <= 9, p100 .. " " .. a100)
  assert(not f0[60] and not f100[120] and not f100[#f100], "exactly still")
  assert(quake(50, 60) < quake(50, 500) / 3)
  assert(quake(50, 500, 3500) == 0, "far off the screen")
  -- on the right it turns the view against the clock, on the left with it
  local function first(x) local _, _, f = quake(100, 500, x) return f[4][3] end
  assert(first(2700) < 0 and first(1100) > 0)
end)

test("no small jumps: the shake is smooth", function()
  local _, _, f = quake(100, 500)
  local turns = 0
  for i = 3, 60 do
    if f[i] and f[i - 1] and f[i - 2] and (f[i][1] - f[i - 1][1]) * (f[i - 1][1] - f[i - 2][1]) < 0 then turns = turns + 1 end
  end
  assert(turns < 29, "white noise turns two times of three: " .. turns)
end)

test("small arms shake nothing at level 0, and a pause holds the shake", function()
  local c = only("60_shake")
  c.env.Nano.setLevel(0)
  for t = 1, 200 do
    c.shots = {shot {tick = t, kind = 0, color = 255}, shot {tick = t, kind = 1, weapon = 9}, shot {tick = t, kind = 5, weapon = 10}}
    assert(not c.draw(t).shake)
  end
  c.env.Nano.setLevel(100)
  for t = 201, 230 do
    c.shots = {shot {tick = t}}
    c.draw(t)
  end
  local a, b = c.draw(230).shake, c.draw(230).shake
  assert(a and a[1] ~= 0 and a[1] == b[1] and a[2] == b[2] and a[3] == b[3])
end)

-- ---- the panel

local function find(drawn, text)
  for _, d in ipairs(drawn) do if d.text == text then return d end end
end
local LEFT = {button = 1}
local OPEN = {key = 186, repeated = false}

-- Opens the panel; the slider's ends and its row.
local function opened(c)
  local tab = find(c.panel(), "SLOP")
  assert(c.input("down", tab.x0, tab.y0, LEFT))
  c.input("up", tab.x0, tab.y0, LEFT)
  local drawn = c.panel()
  local title = assert(find(drawn, "SLOPIFICATION"))
  -- the slider's track is the first outline after the panel's own
  local outlines = {}
  for _, d in ipairs(drawn) do if d.kind == "rect" then outlines[#outlines + 1] = d end end
  local track = outlines[3]
  return track.x0, track.x1 - 1, (track.y0 + track.y1) // 2, title, drawn
end

test("the panel fits screens of every size, and shows its number", function()
  for _, size in ipairs {{640, 480}, {800, 600}, {1024, 768}, {1920, 1080}, {3840, 2160}} do
    local c = client()
    c.width, c.height = size[1], size[2]
    local x0, x1, _, _, drawn = opened(c)
    assert(find(drawn, "50") and find(drawn, "sloppier") and x1 - x0 > 150)
    for _, name in ipairs(NAMES) do assert(find(drawn, name), name) end
  end
end)

test("the slider: drag, click, wheel, and what is saved", function()
  local c = client()
  local x0, x1, y = opened(c)
  assert(c.input("down", x0, y, LEFT))
  assert(c.env.Nano.level == 0, "applies at once")
  c.input("move", x1, y - 300)                       -- off the panel, still dragging
  assert(c.env.Nano.level == 100 and c.saves == 0)
  c.input("move", x1 + 500, y)
  assert(c.env.Nano.level == 100)
  c.input("move", (x0 + x1) // 2, 5)
  assert(c.env.Nano.level == 50)
  c.dialog = true                                    -- a dialog opens, and hides the panel
  assert(c.input("up", x0, y, LEFT), "the release is ours")
  c.dialog = false
  assert(c.saves == 1)
  c.input("move", x1, y)
  assert(c.env.Nano.level == 50, "the drag has ended")
  assert(c.input("down", x0 + (x1 - x0) * 3 // 4, y, LEFT) and c.input("up", x0 + (x1 - x0) * 3 // 4, y, LEFT))
  assert(c.env.Nano.level == 75 and c.saves == 2)
  assert(c.input("wheel", x0, y, {steps = 2}) and c.env.Nano.level == 85 and c.saves == 2)
  for _ = 1, 9 do c.input("wheel", x0, y, {steps = 1}) end
  assert(c.env.Nano.level == 100)
  c.clock = 1000
  c.panel()
  assert(c.saves == 3 and c.saved == "slop 1 level=100", c.saved)
end)

test("only what is on the tab or the panel is kept from the game", function()
  local c = client()
  local events = {{"down", LEFT}, {"down", {button = 2}}, {"up", LEFT}, {"up", {button = 2}}, {"move"}, {"wheel", {steps = 1}}}
  for _, e in ipairs(events) do assert(not c.input(e[1], 900, 500, e[2]), e[1]) end
  local tab = find(c.panel(), "SLOP")
  assert(c.input("down", tab.x0, tab.y0, {button = 2}) and not find(c.panel(), "SLOPIFICATION"))
  local x0, _, y, title = opened(c)
  for _, e in ipairs(events) do assert(not c.input(e[1], 900, 500, e[2]), e[1]) end
  assert(c.input("down", title.x0, title.y0, LEFT) and c.input("down", x0, y, {button = 2}) and c.input("wheel", title.x0, title.y0, {steps = 1}))
  assert(c.env.Nano.level == 50)
  assert(not c.input("up", x0, y, LEFT), "no drag to end")
  assert(not c.input("keydown", 0, 0, {key = 65}) and not c.input("char", 0, 0, {char = 65}) and not c.input("keyup", 0, 0, OPEN))
  c.covered = true
  assert(#c.panel() == 0 and not c.input("down", x0, y, LEFT))
end)

test("the key opens and closes it, but not while typing or in a dialog", function()
  local function shown(c) return find(c.panel(), "SLOPIFICATION") ~= nil end
  local c = client()
  assert(c.input("keydown", 0, 0, OPEN) and shown(c))
  assert(c.input("keydown", 0, 0, {key = 186, repeated = true}) and shown(c), "held down")
  assert(c.input("keydown", 0, 0, OPEN) and not shown(c))
  assert(not c.input("keydown", 0, 0, {key = 186, ctrl = true}), "with Ctrl it is the game's")
  for _, block in ipairs {"typing", "dialog", "covered"} do
    c[block] = true
    assert(not c.input("keydown", 0, 0, OPEN))
    c[block] = nil
    assert(not shown(c), block)
  end
  c = client {settings = {50, 1}}
  assert(not c.input("keydown", 0, 0, OPEN) and c.input("keydown", 0, 0, {key = 222}) and shown(c))
  c = client {settings = {50, 2}}
  assert(not c.input("keydown", 0, 0, OPEN))
end)

test("the switches turn effects off and on, but none that isn't loaded", function()
  local c = client {["50_wakes"] = true}
  c.explosions = {{id = 1, x = 1500, z = 1500, h = 80, frame = 0, size = 300, splash = false}}
  c.draw(1)
  local _, _, _, _, drawn = opened(c)
  local function click(name)
    local d = find(drawn, name)
    assert(c.input("down", d.x0, d.y0, LEFT))
    c.input("up", d.x0, d.y0, LEFT)
  end
  assert(c.draw(2).water and #c.draw(3).ring > 0)
  click("water")
  click("shockwaves")
  assert(not c.draw(4).water and #c.draw(5).ring == 0 and c.draw(5).glow)
  assert(c.saved == "slop 1 level=50 shockwaves=0 water=0", c.saved)
  click("wakes")
  assert(c.saves == 2)
  local again = client {saved = c.saved}
  assert(not again.draw(1).water and again.draw(2).glow)
  click("water")
  assert(c.draw(6).water)
end)

test("the level is what was saved, else the setting", function()
  local function level(o) return client(o).env.Nano.level end
  assert(level() == 50 and level {settings = {0}} == 0 and level {settings = {100}} == 100)
  assert(level {settings = {20}, saved = "slop 1 level=80 glow=0"} == 80)
  for _, junk in ipairs {"", "junk", "slop 2 level=3", "slop 1 level=x", "slop 1", ("x"):rep(4096)} do
    assert(level {settings = {20}, saved = junk} == 20, junk)
  end
  assert(level {saved = "slop 1 level=999"} == 100)
  -- a btm that can't save, nor shake
  local c = client {old = true}
  local x0, _, y, _, drawn = opened(c)
  assert(c.input("down", x0, y, LEFT) and c.input("up", x0, y, LEFT) and c.env.Nano.level == 0 and find(drawn, "shake"))
  c.draw(1)
end)

test("the view holds still while the panel is open", function()
  local c = client()
  c.draw(1)
  c.explosions = {{id = 1, x = 1500, z = 1500, h = 80, frame = 0, size = 400, splash = false}}
  assert(c.draw(2).shake)
  c.input("keydown", 0, 0, OPEN)
  assert(not c.draw(3).shake)
  c.input("keydown", 0, 0, OPEN)
  assert(c.draw(4).shake)
end)

-- ---- smoke, tracks and shadows

test("a big gun's shot smokes along its flight, and wisps rise where it stood; others don't", function()
  for _, level in ipairs {0, 100} do
    local c = only("62_smoke")
    c.env.Nano.setLevel(level)
    c.draw(9)
    c.shots = {shot {tick = 10, weapon = 3}}
    c.draw(10)
    c.shots[1].x = 1512
    local f = c.draw(12)
    assert(#f.puff >= 3)
    for _, p in ipairs(f.puff) do assert(p[1] > 628, "to the east, where the shot flies") end
    c.shots = {}
    local before = c.draw(50)
    assert(#before.puff >= 2)
    local after = c.draw(51)
    assert(after.puff[1][3] > before.puff[1][3], "it rises")
    same(after, c.draw(51))
    same(after, c.draw(51, {1100, 1040}), -100, -40)
    assert(#c.draw(110).puff == 0)
    -- a machine gun, a unit's death, a laser and a missile
    c.shots = {shot {tick = 111, weapon = 4}, shot {tick = 111, weapon = 5}, shot {tick = 111, weapon = 6, kind = 0}, shot {tick = 111, weapon = 9, kind = 1}}
    for t = 111, 120 do assert(#c.draw(t).puff == 0) end
  end
end)

test("shadows are asked for in every frame", function()
  local f = client().draw(1)
  assert(f.shadows[1] > 0)
end)

test("a kbot leaves left and right footprints in turn", function()
  local c = only("64_tracks")
  c.boats = {land {type = 7}}
  local f = walk(c, 1, 100, c.boats[1], 1.5, 0)
  assert(#f.mark >= 5 and #f.mark <= 16, #f.mark)
  local marks = f.mark
  table.sort(marks, function(a, b) return a[2] < b[2] end)
  for i, m in ipairs(marks) do
    assert(m[1] == "foot" and m[4] > m[2] and m[3] == m[5], "along the way")
    if i > 1 then
      assert((m[3] - marks[i - 1][3]) * (i > 2 and marks[i - 1][3] - marks[i - 2][3] or m[3] - marks[i - 1][3]) * (i > 2 and -1 or 1) > 0, "in turn")
      assert(m[7] ~= marks[i - 1][7])
    end
  end
end)

test("a tank leaves two unbroken treads, a car two thin wheel tracks", function()
  local half = {}
  for kind, type in pairs {tread = 2, wheel = 8} do
    local c = only("64_tracks")
    c.boats = {land {type = type}}
    walk(c, 1, 60, c.boats[1], 1.5, 0)
    walk(c, 61, 100, c.boats[1], 1, 1)
    local f = walk(c, 101, 140, c.boats[1], 0, 1.5)
    local ends, starts = {}, 0
    for _, m in ipairs(f.mark) do
      assert(m[1] == kind)
      half[kind] = m[6]
      ends[string.format("%.2f %.2f", m[4], m[5])] = true
    end
    for _, m in ipairs(f.mark) do if not ends[string.format("%.2f %.2f", m[2], m[3])] then starts = starts + 1 end end
    assert(#f.mark >= 12 and starts == 2, starts .. " loose ends")
  end
  assert(half.tread > half.wheel)
end)

test("no tracks: aircraft, hovercraft, ships, buildings, carried units, under water, on the spot, or jumping", function()
  local c = only("64_tracks")
  for _, t in ipairs {{type = 1}, {type = 3}, {type = 4}, {type = 5}, {type = 6}, {type = 2, h = 130}, {type = 2, building = true}} do
    c.boats = {land(t)}
    assert(#walk(c, c.now + 1, c.now + 60, c.boats[1], 1.5, 0).mark == 0, "type " .. t.type)
  end
  c.boats = {land {type = 2, x = 100, h = 20}}
  c.draw(c.now + 1)
  for t = c.now + 1, c.now + 100 do
    c.boats[1].x = c.boats[1].x + 1.5
    assert(#c.draw(t, {0, 1000}).mark == 0)
  end
  c.boats = {land {type = 2}}
  for t = c.now + 1, c.now + 100 do
    c.boats[1].x = 1400 + t % 2 * 3
    assert(#c.draw(t).mark == 0, "on the spot")
  end
  for i = 1, 9 do
    c.boats[1].x = 1000 + i * 100
    assert(#c.draw(c.now + 1).mark == 0, "a jump")
  end
end)

test("tracks stay when their unit is gone, tell nothing of the way it went unseen, and fade", function()
  local c = only("64_tracks")
  c.env.Nano.setLevel(0)
  local u = land {type = 2}
  c.boats = {u}
  local a = walk(c, 1, 100, u, 1.5, 0)
  c.boats = {}
  local b = c.draw(101)
  assert(#a.mark > 6 and #b.mark == #a.mark)
  same(b, c.draw(101))
  same(b, c.draw(101, {1100, 1040}), -100, -40)
  u.x = u.x + 60
  c.boats = {u}
  local f = walk(c, 140, 200, u, 1.5, 0)
  assert(#f.mark > #b.mark)
  for _, m in ipairs(f.mark) do assert(m[4] - m[2] < 45 and not (m[2] < 680 and m[4] > 700), "over the gap") end
  c.boats = {}
  assert(c.draw(800).mark[1][8] < b.mark[1][8])
  assert(#c.draw(1100).mark == 0)
end)

test("every setting can be off alone, and all of them", function()
  for _, name in ipairs(FAMILIES) do
    local c = client {[name] = true}
    for t = 1, 60 do battle(c, t) c.draw(t) end
  end
  local c = only()
  for t = 1, 60 do battle(c, t) c.draw(t) end
  assert(#c.frame.light == 0)
end)

-- ---- the long ones: every frame's limits are checked in all of them

-- Each instruction limit holds in every frame, at every level.
for _, level in ipairs {0, 50, 100} do
  for run = 1, 2 do
    long("a huge battle at level " .. level .. " keeps to the limits, run " .. run, function()
      local c = client()
      c.env.Nano.setLevel(level)
      c.bare = true
      for t = 1, 1700 do battle(c, t) c.draw(t) end
    end)
  end
end

long("10000 ticks of a huge battle at changing levels don't grow the memory", function()
  collectgarbage()
  local empty = collectgarbage("count")
  local c = client()
  local early
  c.bare = true
  for t = 1, 10000 do
    battle(c, t)
    if t % 100 == 0 then c.env.Nano.setLevel(t // 100 * 37 % 101) end
    counted = t % 10 == 0       -- the runs above count every frame
    c.draw(t)
    if t % 500 == 0 then
      c.frame = nil
      c.env.Nano.setLevel(100)
      collectgarbage()
      local used = collectgarbage("count") - empty     -- the test's own shots and boats too
      peak.memory = math.max(peak.memory, used)
      if t == 1500 then early = used end
      if t > 1500 then assert(used < early * 1.1 + 20, "memory grew from " .. early .. " to " .. used .. " KiB") end
    end
  end
  counted = true
  assert(peak.memory < ARENA / 2, "too much for the arena: " .. peak.memory)
end)

long("300 land units drive for 10000 ticks", function()
  local c = only("64_tracks", "66_shadows")
  c.env.Nano.setLevel(100)
  local units, early, empty = {}, nil, collectgarbage("count")
  for i = 1, 300 do
    units[i] = land {id = i, type = ({2, 7, 8})[i % 3 + 1], x = 1050 + i % 20 * 85, z = 1050 + i // 20 * 60, speed = 1 + i % 4, turn = i}
  end
  c.boats, c.bare = units, true
  for t = 1, 10000 do
    for _, u in ipairs(units) do
      local a = u.turn + t * .01
      u.x, u.z = u.x + math.cos(a) * u.speed, u.z + math.sin(a) * u.speed
    end
    counted = t % 5 == 0
    c.draw(t, {1000 + t % 500, 1000})
    if t % 1000 == 0 then
      c.frame = nil
      collectgarbage()
      local used = collectgarbage("count") - empty
      peak.memory = math.max(peak.memory, used)
      if t == 3000 then early = used end
      if t > 3000 then assert(used < early * 1.1 + 20, "memory grew from " .. early .. " to " .. used .. " KiB") end
    end
  end
  counted = true
end)

if PART then
  math.randomseed(PART)
  local failed = false
  for _, t in ipairs(parts[PART]) do
    local ok, e = xpcall(t[2], debug.traceback)
    counted = true
    print((ok and "ok    " or "FAIL  ") .. t[1])
    if not ok then failed = true print(e) end
  end
  print(string.format("PEAK %d %d %d %d %d %d %d", peak.light, peak.ring, peak.wake, peak.puff, peak.mark, peak.firings, peak.memory // 1))
  print(failed and "FAILED" or "PASSED")
  os.exit(not failed)
end

local interpreter = arg[-1]
local windows = package.config:sub(1, 1) == "\\"
local running, passed = {}, 0
for i = 1, #parts do
  local command = string.format('"%s" "%s" %d 2>&1', interpreter, arg[0], i)
  running[i] = assert(io.popen(windows and '"' .. command .. '"' or command))
end
local most = {0, 0, 0, 0, 0, 0, 0}
for i = 1, #parts do
  -- a part that dies says neither PASSED nor FAILED, and so fails
  for line in running[i]:lines() do
    local k = 0
    if line:find("^PEAK ") then
      for v in line:gmatch("%d+") do k = k + 1 most[k] = math.max(most[k], tonumber(v)) end
    elseif line == "PASSED" then passed = passed + 1
    elseif line ~= "FAILED" then print(line) end
  end
  running[i]:close()
end
print(string.format("%d of %d parts passed. Most in a frame: %d lights, %d rings, %d wakes, %d puffs, %d marks; most in a call: %dk of 1000k instructions; live memory %d KiB",
  passed, #parts, table.unpack(most)))
os.exit(passed == #parts)
