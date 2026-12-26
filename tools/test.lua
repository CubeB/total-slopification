-- Tests the scripts with a fake btm, from the repository's folder: lua tools/test.lua (Lua 5.4)
-- It holds the scripts to the sandbox's libraries, to the limits of a frame, and to btm's instruction limit and arena.
--
-- The tests run in parts, each a Lua of its own, as many at once as there are processors. `lua tools/test.lua N` runs part N alone, here,
-- `lua tools/test.lua N 2 8` the second of 8 slices of it, and `lua tools/test.lua nuke` the parts of tools/tests/nuke.lua. Such a file gets what it needs as one table: see "Files of tests".
local FILES = {"00_common", "01_scene", "01_stock", "02_slop", "03_paint", "04_shaders", "05_looks", "05_models", "10_flares", "20_shockwaves", "30_glow", "40_water", "50_wakes", "60_shake", "62_smoke",
  "64_tracks", "66_shadows", "67_crisp", "68_debris", "69_scorch", "70_wreckage", "71_casings", "72_drop", "73_jets", "74_hitmarkers", "75_nuke", "76_combo",
  "77_haze", "78_nature", "79_nanolathe", "80_panel", "86_slop101", "88_lensflares", "90_lights"}
local FAMILIES = {"10_flares", "20_shockwaves", "30_glow", "40_water", "50_wakes", "60_shake", "62_smoke", "64_tracks", "66_shadows",
  "67_crisp", "69_scorch", "70_wreckage", "71_casings", "72_drop", "73_jets", "74_hitmarkers", "75_nuke", "76_combo", "77_haze",
  "78_nature", "79_nanolathe", "88_lensflares"}
local NAMES = {"flares", "shockwaves", "glow", "water", "wakes", "shake", "smoke", "tracks", "shadows", "drop", "wreckage", "lensflares", "crisp",
  "hitmarkers", "combo", "scorch", "casings", "jets", "nuke", "haze", "nature", "nanolathe", "sounds"}
local TESTS = {"hits", "combo", "scorch", "casings", "jets", "nuke", "haze", "nature", "nanolathe", "stock", "damage", "shaders"}     -- in tools/tests, if there
local ALWAYS = {"00_common", "01_scene", "01_stock", "02_slop", "03_paint", "04_shaders", "05_looks", "05_models", "68_debris", "80_panel", "86_slop101", "90_lights"}
local KINDS = {"light", "ring", "wake", "puff", "mark", "shard", "flare", "topple", "haze", "trail", "gust", "build"}
local LIMIT = {light = 1024, ring = 64, wake = 4096, puff = 2048, mark = 8192, shard = 4096, flare = 64, topple = 1024, haze = 256, trail = 2048, gust = 64,
  build = 128}
local MOST_FIRINGS = 6000       -- in all callbacks of a frame
local MAX_FIRINGS = 1000        -- of a count hook of period 1000, in one callback
local ARENA = 16 * 1024         -- KiB
local SEA = 60
local PART, SLICE, SLICES = ...
SLICE, SLICES = tonumber(SLICE or 1), tonumber(SLICES or 1)
local MOST_TESTS = 8            -- in one part, before it is run in slices

local peak = {firings = 0, memory = 0, light = 0, ring = 0, wake = 0, puff = 0, mark = 0, shard = 0, flare = 0, topple = 0,
  haze = 0, trail = 0, gust = 0, build = 0}
local firedInFrame = 0

local function finite(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if not (type(v) == "number" and v == v and math.abs(v) < 1e6) then error("argument " .. i .. " is no sane number: " .. tostring(v)) end
  end
end

local stock                     -- makes the fake a btm 0.2.0, below
local counted = true            -- whether instructions are counted, which takes longer than running them
local MAX_LOADING = 10000      -- and in a script's load
local function limited(what, f, ...)
  if not counted then return f(...) end
  local firings = 0
  debug.sethook(function()
    firings = firings + 1
    if firings >= (what:find(" load$") and MAX_LOADING or MAX_FIRINGS) then error("instruction limit reached in " .. what) end
  end, "", 1000)
  local ok, e = xpcall(f, debug.traceback, ...)
  debug.sethook()
  local answer = e
  if what:find(" load$") then peak.load = math.max(peak.load or 0, firings) return end
  peak.firings, firedInFrame = math.max(peak.firings, firings), firedInFrame + firings
  peak[what] = math.max(peak[what] or 0, firings)
  if not ok then error(what .. ": " .. e, 0) end
  return answer
end

-- Makes the fake one of btm 0.2.0: what that has not is not there, and what is drawn is held to its limits, as it raises an error past them.
local STOCK = {
  View = {"units", "contacts", "projectiles", "features", "orders", "player", "players", "sight", "sightGrid"},
  Map = {"size", "height", "metal"},
  Client = {"on", "startTick", "late", "tick", "time", "setting", "file", "log", "held"},
  units = {"id", "type", "owner", "x", "y", "z", "heading", "health", "kills", "own", "allied", "selectable", "building", "group", "order"},
  projectiles = {"weapon", "x", "y", "z"},
  unit = {"name", "unitname", "footprintX", "footprintZ", "energy", "metal", "health", "builder", "flying", "mobile", "buildRange", "weapons", "categories"},
}
local function set(list) local s = {} for _, k in ipairs(list) do s[k] = true end return s end
function stock(env, c, off)
  env.Fx = nil
  for _, name in ipairs {"View", "Map", "Client"} do
    local has = set(STOCK[name])
    for k in pairs(env[name]) do if not has[k] then env[name][k] = nil end end
  end
  for _, what in ipairs {"units", "projectiles"} do
    local all, has = env.View[what], set(STOCK[what])
    env.View[what] = function(names)
      for _, k in ipairs(names) do if not has[k] then error("unknown column " .. k) end end
      return all(names)
    end
  end
  env.View.sight = function(x, z)
    assert(math.type(x) == "integer" and math.type(z) == "integer")
    return c.hidden and c.hidden(x, z) and 1 or 2
  end
  local has = set(STOCK.unit)
  for i, d in ipairs(env.UnitDefs) do
    local only = {weapons = {3}, energy = 1000, builder = false, buildRange = 0}
    for k in pairs(has) do if only[k] == nil then only[k] = d[k] end end
    env.UnitDefs[i] = only
  end
  env.WeaponDefs = setmetatable({}, {__index = function(_, i) return {name = "GUN" .. i, range = 400, coverage = 0, area = i % 3 == 2 and 200 or 32, reload = 30} end})
  env.FeatureDefs = {{name = "Tree1", metal = 0, energy = 250, geothermal = false}, {name = "Rock1", metal = 20, energy = 0, geothermal = false}}
  env.Client.file = function(path) return c.files and c.files[path] end
  c.moves = {}
  env.UI.camera = function(x, z)
    assert(math.type(x) == "integer" and math.type(z) == "integer")
    c.camera = {x - (c.width - 128) // 2, z - (c.height - 64) // 2}      -- btm moves it before it draws
    c.moves[#c.moves + 1] = c.camera
  end
  -- images and drawing
  local images, last = {}, 0
  c.images, c.drawn, c.kinds = 0, 0, {}
  local function image(w, h)
    if c.images >= 256 then return nil end
    c.images, last = c.images + 1, last + 1
    images[last] = {w, h}
    return last
  end
  local function whole(...) for i = 1, select("#", ...) do local v = select(i, ...) assert(v == math.floor(v) and math.abs(v) <= 1e6, "no whole pixel") end end
  -- Whole numbers that fit in so many bytes, checked in one call: btm does it outside the instructions, and so it mustn't count here.
  local function listed(form, list) string.pack("<" .. form:rep(#list), table.unpack(list)) end
  local function count(kind, n)
    assert(c.layer or c.screen, kind .. " outside a draw callback")
    c.drawn = c.drawn + n
    local k = (c.layer or "screen") .. "/" .. kind
    c.kinds[k] = (c.kinds[k] or 0) + n
  end
  env.Image = {
    pixels = function(w, h, bytes) whole(w, h) assert(#bytes == w * h, "an image of the wrong size") return image(w, h) end,
    recolor = function(i, from, to) whole(from, to) assert(to > 0 and to < 256) return image(images[i][1], images[i][2]) end,
    free = function(i) assert(images[i], "freed twice") images[i], c.images = nil, c.images - 1 end,
    size = function(i) return images[i][1], images[i][2] end,
  }
  local fill, rect, text = env.Draw.fill, env.Draw.rect, env.Draw.text
  env.Draw = {rect = rect,
    -- text may be in the view's layers too, at any place
    text = function(x, y, words, colour, font)
      if not c.layer then return text(x, y, words, colour, font) end
      whole(x, y, colour)
      assert(type(words) == "string" and (font == "small" or font == "normal") and colour >= 0 and colour < 256)
      count("text", 1)
    end,
    images = function(i, xs, ys)
      assert(images[i] and #xs == #ys and #xs > 0)
      listed("i3", xs) listed("i3", ys)
      count("images", #xs)
    end,
    image = function(i, x, y) assert(images[i]) whole(x, y) count("image", 1) end,
    dots = function(xs, ys, colours, size)
      assert(#xs == #ys and #xs == #colours and size >= 1 and size <= 1024)
      listed("i3", xs) listed("i3", ys) listed("I1", colours)
      count("dots", #xs)
    end,
    circle = function(x, y, r, colour, dashes)
      whole(x, y, r, dashes or 1)
      assert(r >= 0 and r <= 32767 and colour >= 0 and colour < 256 and (dashes or 1) >= 1 and (dashes or 1) <= 1000)
      count("circle", 1)
    end,
    fill = function(x0, y0, x1, y1, colour)
      if c.screen then return fill(x0, y0, x1, y1, colour) end
      whole(x0, y0, x1, y1)
      assert(colour >= 0 and colour < 256)
      count("fill", 1)
    end,
    clip = function() end,
  }
  -- looks of units and features (specs/client-lua.md, section 4.19)
  if off.looks then
    local FIELDS = {x = 4096, y = 4096, up = 4096, lean = 1e6, toward = 1e6, bendX = 4096, bendY = 4096}
    for _, k in ipairs {"red", "green", "blue", "tint", "shade", "alpha", "shadow", "solid", "split", "aboveRed", "aboveGreen", "aboveBlue", "aboveTint", "aboveShade",
      "aboveAlpha"} do FIELDS[k] = 1 end
    c.looks, c.given, c.looking = {}, {}, off.looks
    local function give(ids, more, columns)
      count("looks", 1 + #ids)
      assert(not more or #more == #ids)
      for k, v in pairs(columns) do
        local most = FIELDS[k] or error("no field " .. tostring(k))
        for i = 1, #ids do
          local own = type(v) == "table" and v[i] or v
          finite(own)
          assert(math.abs(own) <= most and (most > 1 or own >= 0), k .. " is out of its range")
          local id = more and ids[i] .. "," .. more[i] or ids[i]
          c.given[id] = c.given[id] or {}
          c.given[id][k] = own
        end
      end
    end
    env.Look = {
      unit = function(id, fields) give({id}, nil, fields) end,
      feature = function(cx, cz, fields) give({cx}, {cz}, fields) end,
      units = function(ids, columns) give(ids, nil, columns) end,
      features = function(cxs, czs, columns) give(cxs, czs, columns) end,
      shadows = function(on) c.given.shadows = on end,
      state = function() return c.looking end,
    }
  end
  if not off.shaders then return end
  -- with the mod's own shaders and pictures (section 4.16, version 1.3): an effect takes 256 values, shapes 65536 and as many shapes
  c.states, c.sent, c.pending, c.pictures, c.asked, c.shapes, c.effects = {}, {}, {}, {}, {}, {}, {}
  local f = assert(io.open("shaders/steps.json", "rb"))
  local json = f:read("a")
  f:close()
  local at = json:find('"steps"', 1, true)
  for name in json:sub(1, at):gmatch('"name": "([^"]+)"') do c.pictures[name] = 1 end
  for step in json:sub(at):gmatch('{"name": [^\n]+}') do
    local name = step:match('"name": "([^"]+)"')
    local w = assert(io.open("shaders/" .. (step:match('"of": "([^"]+)"') or name) .. ".wgsl", "rb"))
    c.states[name .. ".wgsl"], c.effects[name .. ".wgsl"] = "on", w:read("a"):find("fn effect(", 1, true) and true or false
    w:close()
  end
  env.Shader = {
    version = function() return 3 end,
    time = function() return c.took end,
    limit = function() return c.limit end,          -- from version 1.8 of the interface on
    made = function(name) return c.pictures[name] or error("the mod has no picture " .. tostring(name)) end,
    state = function(name)
      c.asked[name] = true
      return c.states[name] or error("the mod has no shader " .. tostring(name))
    end,
    send = function(name, bytes, shapes)
      assert(c.states[name], "the mod has no shader " .. tostring(name))
      assert(#bytes % 16 == 0 and #bytes <= (c.effects[name] and 4096 or 1048576), "too many values for " .. name)
      assert(math.type(shapes) == "integer" and shapes >= 0 and shapes <= 65536)
      c.pending[name], c.shapes[name] = bytes, shapes
      count("numbers", 1 + #bytes // 16 + shapes)
    end,
  }
end

-- One client's Lua state. `off` is a set of scripts not loaded, and may have `lava`, `saved` (what btm kept), `old` (a btm without
-- Fx.shake and Client.save) and `settings`, {slopification, panel_key}.
-- `setup(env, c)` may change the fake before the scripts are loaded.
local function client(off, setup)
  off = off or {}
  local c = {features = {}, deaths = {}, hits = {}, shots = {}, explosions = {}, boats = {}, covered = false, logged = {}, now = 0, clock = 0, saved = off.saved, saves = 0,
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
      assert(name == "frame" or name == "draw" or name == "drawscreen" or name == "input" or name == "drawground" or name == "drawworld"
        or not off.old and (name == "frame2" or name == "draw2"), "Client.on " .. name)
      assert(not c.callbacks[name], "a second Client.on replaces the first")
      c.callbacks[name] = f
    end,
    setting = function(n)
      local s = off.settings or {}
      return ({1, 1, 1, 1, 1, 1, 1, 1, 1, s[1] or 50, s[2] or 0})[n] or 1
    end,
    startTick = off.startTick or 1,
    time = function() return c.clock + c.now * 33 end,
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
    crisp = not off.old and function(on) c.frame.crisp = on end or nil,
    flare = not off.old and function(...) local l = c.frame.flare l[#l + 1] = {...} end or nil,
    lift = not off.old and function(unit, up) finite(unit, up) assert(up >= 0) c.frame.lift[unit] = up end or nil,
    mark = not off.old and function(kind, ...)
      assert(kind == "crater" or kind == "scorch" or kind == "oil")
      local x, y, _, _, radius, _, alpha = ...
      finite(x, y, radius, alpha)
      assert(radius <= 256)
      if kind == "crater" then c.frame.crater = {...} end
      table.insert(c.frame.blot, {kind, ...})
    end or nil,
    wind = not off.old and function(...) finite(...) c.frame.wind = {...} end or nil,
    gust = not off.old and function(...) local l = c.frame.gust l[#l + 1] = {...} end or nil,
    build = not off.old and function(...) local l = c.frame.build l[#l + 1] = {...} end or nil,
    grade = not off.old and function(t) local l = c.frame.grade l[#l + 1] = t end or nil,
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
  -- Not looked at here, but for being there: the files of tests look closer.
  env.Client.sound, env.Client.file = function() return true end, function() end
  if not off.old then env.Fx.shards, env.Fx.topples = batch("shard", 11), batch("topple", 5) end
  if not off.old then
    env.Fx.hazes, env.Fx.trails = batch("haze", 5), batch("trail", 13)
    for single, plural in pairs {haze = "hazes", trail = "trails"} do
      env.Fx[single] = function(first, ...) env.Fx[plural]({first}, ..., 1) end
    end
  end

  -- The range of each argument.
  local PLACE, SIZE, PART, ANY = {-1e6, 1e6}, {1e-9, 1e6}, {0, 1}, {0, 1e6}
  local RANGES = {
    light = {PLACE, PLACE, SIZE, ANY, ANY, ANY, ANY},
    ring = {PLACE, PLACE, SIZE, SIZE, ANY},
    wake = {PLACE, PLACE, PLACE, PLACE, SIZE, SIZE, PART, PART, PART, PART},
    puff = {PLACE, PLACE, PLACE, SIZE, PART, ANY, ANY, ANY, ANY},
    mark = {PLACE, PLACE, PLACE, PLACE, SIZE, ANY, PART},
    shard = {PLACE, PLACE, PLACE, SIZE, PLACE, PLACE, PLACE, PART, PART, PART, PART},
    topple = {ANY, ANY, {0, 1.6}, PLACE, PART},
    flare = {PLACE, PLACE, SIZE, ANY, PART, PART, PART},
    haze = {PLACE, PLACE, PLACE, {1e-9, 1024}, {0, 32}},
    trail = {PLACE, PLACE, PLACE, PLACE, {0, 256}, {0, 256}, PLACE, PLACE, PART, PART, {0, 16}, {0, 16}, {0, 16}},
    gust = {PLACE, PLACE, {0, 4096}, {0, 1024}, {0, 4}},
    build = {ANY, {0, 4}, {0, 16}, {0, 16}, {0, 16}},
  }
  local function within(kind, i, v, range)
    if not (type(v) == "number" and v >= range[1] and v <= range[2]) then error(kind .. ": argument " .. i .. " is " .. tostring(v)) end
  end

  -- Holds what the frame asked for to the limits and ranges, and makes a row of each entry if `rows`.
  local function check(f, rows)
    local count = {light = 0, ring = #f.ring, wake = 0, puff = 0, mark = 0, shard = 0, flare = #f.flare, topple = 0, haze = 0, trail = 0,
      gust = #f.gust, build = #f.build}
    count.mark = #f.blot
    for _, kind in ipairs {"flare", "gust", "build"} do
      for _, p in ipairs(f[kind]) do
        assert(#p == #RANGES[kind])
        for i, range in ipairs(RANGES[kind]) do within(kind, i, p[i], range) end
      end
    end
    for _, t in ipairs(f.grade) do
      for k in pairs(t) do assert(k == "hue" or k == "saturation" or k == "contrast" or k == "flash", k) end
      finite(t.hue or 0, t.saturation or 1, t.contrast or 1)
      if t.flash then finite(table.unpack(t.flash)) assert(#t.flash == 4 and t.flash[4] >= 0 and t.flash[4] <= 1) end
    end
    for _, p in ipairs(f.ring) do
      assert(#p == 5)
      for i, range in ipairs(RANGES.ring) do within("ring", i, p[i], range) end
    end
    for _, call in ipairs(calls) do
      local kind, n = call.kind, call.n
      assert(math.type(n) == "integer" and n > 0 and type(call[1]) == "table")
      if kind == "mark" then
        local round = call.first == "scorch" or call.first == "oil" or call.first == "crater"
        assert(round or call.first == "foot" or call.first == "tread" or call.first == "wheel")
        if round then call[3], call[4], call[6] = 0, 0, 0 end      -- not looked at
      end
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
  for _, what in ipairs {"projectiles", "explosions", "units", "features", "deaths", "hits"} do
    env.View[what] = function(names)
      local all = columns[what]
      local out = {n = all.n}
      for _, column in ipairs(names) do out[column] = all[column] or error("unknown column " .. column) end
      return out
    end
  end
  if off.old then env.View.hits = nil end
  if off.told then env.View.hits, env.View.deaths = nil, nil end        -- a btm that tells the damage and an explosion's picture instead
  env.View.players = function() return {n = 2, index = {0, 1}, color = {0, 1}} end
  env.FeatureDefs = {{category = "trees"}, {category = "rocks"}}
  local ship = {mobile = true, footprintX = 3, footprintZ = 3, metal = 400, flying = false, canHover = false, floater = true, minWaterDepth = 0, modelLength = 60, modelWidth = 24,
    modelHeight = 30, health = 100, categories = {}, unitname = "ARMX", movementClass = "TANKSH2"}
  local function as(t) return setmetatable(t, {__index = ship}) end
  env.UnitDefs = {ship, as {floater = false}, as {canHover = true}, as {flying = true}, as {mobile = false}, as {floater = false, minWaterDepth = 20},
    as {floater = false, categories = {KBOT = true}}, as {floater = false, unitname = "corfav"},
    as {floater = false, categories = {COMMANDER = true}}}     -- 2 a tank, 7 a kbot, 8 on wheels, 9 a commander
  -- every third weapon is a big gun, one a machine gun, one the blast of a dying unit
  env.WeaponDefs = setmetatable({}, {__index = function(_, i)
    return {kind = 4, damage = ({[0] = 208, 12, 900})[i % 3], startSmoke = i % 3 < 2, name = i == 99 and "ARM_DISINTEGRATOR" or "GUN"}
  end})
  env.Map = {
    size = function() return 512, 512, SEA end,
    lava = function() return off.lava or false end,
    height = function(x) return x < 500 and 20 or 70 end,
  }
  env.Image = {pixels = function() return 1 end, free = function() end}
  env.Draw = {image = function() end, clip = function() end, dots = function(xs, ys, colours, size)
    if not c.screen then c.frame.dots = {xs, ys, colours, size} end
  end, rgb = function(i)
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
  if off.stock then stock(env, c, off) end
  if setup then setup(env, c) end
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
    c.frame = {light = {}, ring = {}, wake = {}, puff = {}, mark = {}, shard = {}, flare = {}, topple = {}, lift = {}, haze = {}, trail = {},
      gust = {}, build = {}, grade = {}, blot = {}}
    firedInFrame = 0
    c.now = tick
    prepare("projectiles", c.shots, off.stock and {weapon = "weapon", x = "x", y = "h", z = "z"} or {weapon = "weapon", x = "x", y = "h", z = "z", kind = "kind", startX = "sx", startY = "sh",
      startZ = "sz", startSeen = "startSeen", tick = "tick", color = "color", own = not off.old and "own" or nil})
    prepare("explosions", c.explosions, {id = "id", x = "x", y = "h", z = "z", frame = "frame", size = "size", splash = "splash", picture = off.told and "picture" or nil})
    for _, u in ipairs(off.stock and c.boats or {}) do u.kills = u.kills or 0 end
    prepare("units", c.boats, {id = "id", type = "type", x = "x", y = "h", z = "z", heading = "heading", building = "building", owner = "owner",
      health = "health", own = "own", allied = "allied", moving = "moving", bank = "bank",
      kills = off.stock and "kills" or nil, flying = not off.old and "flying" or nil, speed = not off.old and "speed" or nil, built = not off.old and "built" or nil,
      damaged = off.told and "damaged" or nil})
    for _, d in ipairs(c.deaths) do d.byMe = d.byMe or false end
    prepare("deaths", c.deaths, {id = "id", type = "type", owner = "owner", x = "x", y = "h", z = "z", byMe = not off.old and "byMe" or nil})
    prepare("hits", c.hits, {x = "x", y = "h", z = "z", target = "target", type = "type", weapon = "weapon", damage = "damage", kill = "kill"})
    c.deaths, c.hits = {}, {}
    for _, f in ipairs(c.features) do if f.seen == nil then f.seen = true end end
    prepare("features", c.features, {type = "type", cx = "cx", cz = "cz", x = "x", y = "h", z = "z", seen = "seen"})
    limited("frame", c.callbacks.frame)
    if c.callbacks.frame2 then limited("frame2", c.callbacks.frame2) end
    camera = at or c.camera or {1000, 1000}            -- btm scrolls the view between the two
    if c.callbacks.drawground and not c.covered then
      c.layer = "drawground"
      limited("drawground", c.callbacks.drawground)
      c.layer = "drawworld"
      limited("drawworld", c.callbacks.drawworld)
      c.layer = "draw"
    end
    limited("draw", c.callbacks.draw)
    c.layer = nil
    if c.callbacks.draw2 then limited("draw2", c.callbacks.draw2) end
    c.firings = firedInFrame
    if c.pending then c.sent, c.pending = c.pending, {} end       -- they count for one frame
    if c.given then c.looks, c.given = c.given, {} end
    assert(firedInFrame < (off.stock and 4000 or MOST_FIRINGS), "too many instructions in a frame")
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
  local s = {x = 1500, z = 1500, h = 80, sx = 1500, sz = 1500, sh = 80, kind = 4, weapon = 3, tick = 0, color = -1, startSeen = true, own = false}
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
        local two = kind == "wake" or kind == "mark" or kind == "trail"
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
local file                      -- the file of tests that is being read
local function test(name, f) table.insert(parts[#parts], {name, f}) end
-- A long test: a part of its own.
local function long(name, f)
  table.insert(parts, 1, {{name, f}, file = file})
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
  c.env.Slopify.setLevel(0)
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
  local b = {id = 1, type = 1, x = 1400, z = 1500, h = 55, heading = 0, building = false, owner = 1, health = 100, own = false,
    allied = false, moving = true, bank = 0, flying = false, speed = 0, built = 1000}
  for k, v in pairs(t or {}) do b[k] = v end
  return b
end

local function middles(f)      -- where the pieces begin, in map positions, by key; the bow's isn't on the boat's path
  local out = {}
  for _, w in ipairs(f.wake) do out[#out + 1] = string.format("%.3f %.3f", w[1], w[2]) end
  return out
end

test("a trail stays on the map, and lives on after the boat stops or is gone", function()
  local c = only("50_wakes")
  local b = boat()
  c.boats = {b}
  c.draw(0)
  local east = function(o) o.x = o.x + 2 end
  local f1 = sail(c, 1, 100, b, east)
  assert(#f1.wake > 14, #f1.wake)       -- two ribbons of 8 and more pieces
  local before = middles(f1)
  local f2 = sail(c, 101, 120, b, function() end)
  local at = {}
  for _, m in ipairs(middles(f2)) do at[m] = true end
  for i, m in ipairs(before) do assert(at[m], "sample " .. i .. " moved: " .. m) end
  c.boats = {}
  assert(#c.draw(150).wake > 0, "lives on")
  assert(#c.draw(400).wake == 0, "ends")
end)

test("the V spreads and thins from the bow on, with churned water behind the stern", function()
  local east = function(o) o.x = o.x + 2 end
  for _, level in ipairs {0, 50, 100, 101} do
    local c = only("50_wakes")
    c.env.Slopify.setLevel(level)
    local b = boat()
    c.boats = {b}
    c.draw(0)
    local f = sail(c, 1, 120, b, east)
    local arms, churn = {}, {}
    for _, w in ipairs(f.wake) do table.insert(w[7] > 0 and arms or churn, w) end
    assert(#arms == #churn + 1 and #churn > 5, #arms .. " " .. #churn)
    -- one ribbon each, from the oldest to the boat; the arms' goes on to the bow and narrows there
    for _, all in ipairs {arms, churn} do
      for i = 2, #all do assert(all[i][1] == all[i - 1][3] and all[i][2] == all[i - 1][4], "a gap") end
    end
    local first, last, bow = arms[1], arms[#arms - 1], arms[#arms]
    assert(first[5] > last[6] * 1.4, "V: " .. first[5] .. " " .. last[6])
    assert(first[7] < last[8] and first[9] < last[10], "it thins")
    assert(bow[6] < bow[5] / 3 and bow[3] > last[3] + 20, "the bow")
    for i = 1, #churn do assert(churn[i][7] == 0 and churn[i][8] == 0 and churn[i][5] < arms[i][5]) end
    assert(churn[1][9] < churn[#churn][10], "it fades")
  end
end)

test("a wake is by the ship's size and speed, softer at 100 than it was to be, and none is there at rest", function()
  local function foam(type, speed, level)
    local c = only("50_wakes")
    c.env.Slopify.setLevel(level or 50)
    local b = boat {type = type}
    c.boats = {b}
    c.draw(0)
    local f, most, width = sail(c, 1, 120, b, function(o) o.x = o.x + speed end), 0, 0
    for _, w in ipairs(f.wake) do most, width = math.max(most, w[9], w[10]), math.max(width, w[5]) end
    return most, width, #f.wake
  end
  local slow, fast = foam(1, .5), foam(1, 2)
  assert(slow > 0 and slow < fast * .7, slow .. " " .. fast)
  assert(foam(1, 1, 0) < foam(1, 1, 50) and foam(1, 1, 50) <= foam(1, 1, 100))
  local _, _, none = foam(1, 0)
  assert(none == 0)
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

test("only boats leave a wake, and hovercraft over water some spray", function()
  for type, wanted in ipairs {true, false, true, false, false, true} do
    local c = only("50_wakes")
    if type == 3 then c.env.Map.height = function() return 20 end end
    c.boats = {boat {type = type}}
    c.draw(0)
    local f = sail(c, 1, 60, c.boats[1], function(o) o.x = o.x + 2 end)
    assert((#f.wake > 0) == wanted, "type " .. type)
    if type == 3 then
      for _, w in ipairs(f.wake) do assert(w[7] == 0 and w[8] == 0, "a hovercraft has no V") end
    end
  end
  -- a hovercraft on land
  local h = only("50_wakes")
  h.boats = {boat {type = 3}}
  h.draw(0)
  assert(#sail(h, 1, 60, h.boats[1], function(o) o.x = o.x + 2 end).wake == 0)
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
  -- one dies every other tick, and another takes its place
  if t % 2 == 0 then
    c.next = c.next + 1
    local u = c.all[t // 2 % #c.all + 1]
    c.deaths = {land {id = u.id, type = u.type, x = u.x // 1, z = u.z // 1}}
    u.id = 1000 + c.next
  end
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
  local t, a = 0, nil
  -- the view shakes only now and then
  repeat
    t = t + 1
    battle(c, t)
    a = c.draw(t)
  until t >= 200 and a.shake or t > 400
  a = c.draw(t)
  local b = c.draw(t)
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

-- The light at a place, with the falloff of the effects pass.
local function brightness(f, x, y)
  local sum = 0
  for _, l in ipairs(f.light) do
    local d = math.sqrt((l[1] - x) ^ 2 + (l[2] - y) ^ 2) / l[3]
    if d < 1 then sum = sum + math.max(l[4], l[5], l[6]) * (1 - d) ^ 2 * (1 - .6 * d) end
  end
  return sum
end

test("200 lasers in one place are not a whiteout", function()
  for level, limit in pairs {[0] = 2.5, [50] = 3.5, [100] = 5} do
    local c = client()
    c.env.Slopify.setLevel(level)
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
    c.env.Slopify.setLevel(level)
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

test("a short beam's light is not much wider than the beam is long", function()
  for _, level in ipairs {0, 100} do
    local c = only("30_glow")
    c.env.Slopify.setLevel(level)
    c.draw(9)
    c.shots = {shot {kind = 0, tick = 5, sx = 1476, x = 1524, color = 255}}
    local f = c.draw(10)
    for _, l in ipairs(f.light) do assert(l[3] < 48) end
    assert(brightness(f, 628, 492) > .3 and brightness(f, 628, 492 + 40) < .05)
  end
end)

test("in a crowd every beam keeps its lights, evenly", function()
  local c = client()
  c.env.Slopify.setLevel(100)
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
    c.env.Slopify.setLevel(level)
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
  c.env.Slopify.setLevel(level)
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

-- The spasms in what shakes: {first tick, last tick, furthest}.
local function spasms(frames, from)
  local all, last = {}, nil
  for t = from or 1, #frames do
    local f = frames[t]
    if f then
      if not last then last = {t, t, 0} all[#all + 1] = last end
      last[2], last[3] = t, math.max(last[3], math.sqrt(f[1] ^ 2 + f[2] ^ 2))
    else
      last = nil
    end
  end
  return all
end

test("an explosion shakes by its size, its place and the level, and it is over in a moment", function()
  local p0, a0, f0 = quake(0, 500)
  local p100, a100, f100 = quake(100, 500)
  assert(p0 > 2 and p0 <= 16 and a0 > .2 and a0 <= 2.3, p0 .. " " .. a0)
  assert(p100 > 20 and p100 <= 96 and a100 > 3 and a100 <= math.deg(.2) + .01, p100 .. " " .. a100)
  assert(quake(50, 500) < p100)
  for _, f in ipairs {f0, f100} do
    local all = spasms(f)
    assert(#all == 1 and all[1][2] - all[1][1] < 14, "one spasm, then exactly still: " .. #all)
  end
  local small = spasms((select(3, quake(100, 100))))
  assert(#small == 1 and small[1][2] - small[1][1] < 9 and small[1][3] < p100, "a smaller blast's is shorter and weaker")
  assert(quake(100, 15) == 0, "a small one shakes nothing")
  assert(quake(50, 500, 3500) == 0, "far off the screen")
end)

test("a spasm kicks to and fro each tick, less and less", function()
  local _, _, f = quake(100, 100)
  local one = spasms(f)[1]
  for t = one[1] + 1, one[2] do
    assert(f[t][1] * f[t - 1][1] + f[t][2] * f[t - 1][2] < 0, "the other way at " .. t)
    assert(f[t][1] ^ 2 + f[t][2] ^ 2 < f[t - 1][1] ^ 2 + f[t - 1][2] ^ 2, "weaker at " .. t)
  end
end)

-- What shakes in a crowded battle with a blast every fourth tick.
local function crowded(c, ticks)
  local frames = {}
  for t = 1, ticks do
    c.explosions = t % 4 == 0 and {{id = t, x = 1300 + t * 37 % 1200, z = 1250 + t * 53 % 600, h = 80, frame = 0, size = 150 + t * 31 % 250, splash = false}} or {}
    frames[t] = c.draw(t).shake or false
  end
  return frames
end

-- Bright things that jump to and fro over a place flash there, so spasms are few; and the user wants no drifting in between.
test("in a long battle the view is still most of the time, with a few spasms; a commander's drop shakes in its own way", function()
  for _, level in ipairs {50, 100, 101} do
    local c = only("60_shake")
    c.env.Slopify.setLevel(level)
    local f = crowded(c, 600)
    local all, still = spasms(f), 0
    for t = 1, #f do if not f[t] then still = still + 1 end end
    assert(#all >= 8 and #all <= 20 and still > 450, level .. ": " .. #all .. " spasms, still " .. still)
    local kinds, seen = 0, {}
    for i = 2, #all do
      local rest = all[i][1] - all[i - 1][2]
      if not seen[rest] then seen[rest], kinds = true, kinds + 1 end
    end
    assert(kinds >= 5, "an even beat feels like a machine: " .. kinds)
  end
  local c = only("60_shake")
  c.env.Slopify.setLevel(100)
  c.env.Slopify.on("frame", "drop", function() c.env.Slopify.dropping = true end)
  assert(#spasms(crowded(c, 600)) == 1, "the drop's is approved as it was: a tremor without a break")
end)

test("what must stay in the view does, however a spasm throws it", function()
  local c = only("60_shake")
  local S = c.env.Slopify
  S.setLevel(101)
  local moved = 0
  for t = 1, 400 do
    c.explosions = t % 4 == 0 and {{id = t, x = 1900, z = 1550, h = 80, frame = 0, size = 400, splash = false}} or {}
    local shake = c.draw(t).shake
    local hx, hy = S.width / 2, S.height / 2
    local l, u, r, d = -hx * .45, -hy + 4, hx * .45, -hy + 64
    local dx, dy = S.inside(l, u, r, d)
    if shake then
      local x, y, s, co, size = shake[1], shake[2], math.sin(shake[3]), math.cos(shake[3]), 1
      for _, k in ipairs {{-1, -1}, {-1, 1}, {1, -1}, {1, 1}} do
        local a, b = k[1] * hx - x, k[2] * hy - y
        size = math.max(size, math.abs(co * a + s * b) / hx, math.abs(co * b - s * a) / hy)
      end
      for _, k in ipairs {{l, u}, {l, d}, {r, u}, {r, d}} do
        local a, b = k[1] + dx, k[2] + dy
        assert(math.abs(x + size * (co * a - s * b)) <= hx + .01 and math.abs(y + size * (s * a + co * b)) <= hy + .01, "out of the view at " .. t)
      end
      if dy ~= 0 then moved = moved + 1 end
    else
      assert(dx == 0 and dy == 0)
    end
  end
  assert(moved > 20)
end)

test("a combo's word gives one spasm, and a frame without a tick adds none", function()
  local c = only("60_shake")
  local S = c.env.Slopify
  S.setLevel(100)
  c.draw(1)
  S.knock(23)
  local first = c.draw(2).shake
  assert(first)
  for _ = 1, 5 do
    local again = c.draw(2).shake
    assert(again[1] == first[1] and again[2] == first[2] and again[3] == first[3], "the same picture again")
  end
  local f = {}
  for t = 3, 90 do f[t - 2] = c.draw(t).shake or false end
  local all = spasms(f)
  assert(#all == 1 and all[1][1] == 1 and all[1][2] < 9, "one, then still")
end)

test("small arms shake nothing at level 0, and a pause holds the shake", function()
  local c = only("60_shake")
  c.env.Slopify.setLevel(0)
  for t = 1, 200 do
    c.shots = {shot {tick = t, kind = 0, color = 255}, shot {tick = t, kind = 1, weapon = 9}, shot {tick = t, kind = 5, weapon = 10}}
    assert(not c.draw(t).shake)
  end
  c.env.Slopify.setLevel(100)
  c.explosions = {{id = 1, x = 1900, z = 1550, h = 80, frame = 0, size = 300, splash = false}}
  c.draw(201)
  local a, b = c.draw(202).shake, c.draw(202).shake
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
  assert(c.env.Slopify.level == 0, "applies at once")
  c.input("move", x1, y - 300)                       -- off the panel, still dragging
  assert(c.env.Slopify.level == 100 and c.saves == 0)
  c.input("move", x1 + 10, y)
  assert(c.env.Slopify.level == 100)
  c.input("move", x1 + 500, y)
  assert(c.env.Slopify.level == 101, "pushed on past the end")
  assert(find(c.panel(), "101") and find(c.panel(), "class is in session"))
  c.input("move", (x0 + x1) // 2, 5)
  assert(c.env.Slopify.level == 50)
  c.dialog = true                                    -- a dialog opens, and hides the panel
  assert(c.input("up", x0, y, LEFT), "the release is ours")
  c.dialog = false
  assert(c.saves == 1)
  c.input("move", x1, y)
  assert(c.env.Slopify.level == 50, "the drag has ended")
  assert(c.input("down", x0 + (x1 - x0) * 3 // 4, y, LEFT) and c.input("up", x0 + (x1 - x0) * 3 // 4, y, LEFT))
  assert(c.env.Slopify.level == 75 and c.saves == 2)
  assert(c.input("wheel", x0, y, {steps = 2}) and c.env.Slopify.level == 85 and c.saves == 2)
  for _ = 1, 5 do c.input("wheel", x0, y, {steps = 1}) end
  assert(c.env.Slopify.level == 100)
  c.input("wheel", x0, y, {steps = 1})
  assert(c.env.Slopify.level == 101)
  c.input("wheel", x0, y, {steps = -1})
  c.input("wheel", x0, y, {steps = 1})
  assert(c.env.Slopify.level == 100)
  c.clock = 1000
  c.panel()
  assert(c.saves == 3 and c.saved == "slop 1 level=100", c.saved)
end)

test("the panel fits at 101 too, on screens of every size", function()
  for _, size in ipairs {{640, 480}, {1024, 768}, {1920, 1080}, {3840, 2160}} do
    local c = client()
    c.width, c.height = size[1], size[2]
    c.env.Slopify.setLevel(101)
    opened(c)
  end
end)

test("101 has a disco, confetti and a flare on every unit; 100 has not", function()
  for _, level in ipairs {100, 101} do
    local c = client(nil)
    c.env.Slopify.setLevel(level)
    c.boats = {boat(), land {id = 2, type = 2, x = 1700}}
    c.draw(1)
    c.explosions = {{id = 1, x = 1500, z = 1500, h = 80, frame = 0, size = 100, splash = false}}
    c.draw(2)
    c.explosions = {}
    local f
    for t = 3, 70 do f = c.draw(t) end
    local turned = false
    for _, g in ipairs(f.grade) do turned = turned or g.hue ~= nil end
    assert(turned == (level == 101) and (#f.flare == 2) == turned and (#f.light >= 5) == turned, #f.flare .. " " .. #f.light)
  end
end)

-- How often the light of the large lights and flares, over the whole view, goes up by a tenth or more, in a second at most. `least` is for another part than a tenth.
local function flashes(c, ticks, step, least)
  least = least or .1
  local rises, low, high, up = {}, 0, 0, false
  for t = 1, ticks do
    step(c, t)
    local f, sum = c.draw(t), 0
    local view = (c.width - 128) * (c.height - 64)
    for _, l in ipairs(f.light) do if l[3] > 150 then sum = sum + math.max(l[4], l[5], l[6]) * l[3] ^ 2 / view end end
    for _, l in ipairs(f.flare) do if l[3] > 250 then sum = sum + .3 * l[4] * l[3] ^ 2 / view end end
    for _, g in ipairs(f.grade) do if g.flash then sum = sum + g.flash[4] end end
    if up then
      high = math.max(high, sum)
      if sum < high - least then up, low = false, sum end
    else
      low = math.min(low, sum)
      if sum > low + least then up, high = true, sum rises[#rises + 1] = t end
    end
  end
  local most = 0
  for i = 1, #rises do
    local n = 0
    for k = i, #rises do if rises[k] - rises[i] < 30 then n = n + 1 end end
    most = math.max(most, n)
  end
  return most, #rises
end

test("large blasts all the time don't flash the view more than 3 times a second", function()
  for _, level in ipairs {0, 100, 101} do
    local c = client()
    c.env.Slopify.setLevel(level)
    local most, all = flashes(c, 400, function(_, t)
      if t % 4 == 0 then
        c.explosions = {{id = t, x = 1300 + t * 37 % 900, z = 1500, h = 80, frame = 0, size = 390, splash = false}}
      else
        c.explosions = {}
      end
    end)
    assert(most <= 3 and all > 0, level .. ": " .. most .. " of " .. all)
  end
end)

test("a strobe of large lights and flares is held to 3 flashes a second, and isn't without the limit", function()
  for _, limit in ipairs {true, false} do
    local c = only()
    local S = c.env.Slopify
    S.on("draw", "strobe", function()
      if S.tick % 6 < 3 then
        S.light(900, 500, 700, 2, 2, 2, 80)
        S.flare(900, 500, 900, 2, 1, 1, 1)
      end
    end)
    if not limit then S.steady = function() return 1 end end
    local most, all = flashes(c, 300, function() end)
    if limit then assert(most <= 3 and all > 3, most .. " of " .. all) else assert(most >= 5, most) end
  end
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
  assert(c.env.Slopify.level == 50)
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
  local c = client {["50_wakes"] = true, ["75_nuke"] = true}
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

test("what is read once a tick is the same for all who ask; flashes begin at most every 600 ms", function()
  local c = only()
  local S = c.env.Slopify
  c.draw(1)
  c.deaths = {land {id = 5, type = 2}}
  c.draw(2)
  assert(#S.deaths() == 1 and S.deaths()[1].id == 5 and S.deaths()[1].byMe == false)
  c.draw(3)
  assert(#S.deaths() == 0)
  c.boats = {boat {id = 3}, land {id = 4, type = 4}}
  c.draw(4)
  assert(S.units().n == 2 and S.units().health[2] == 100)
  local began, tick = 0, 10
  for ms = 0, 3000, 5 do                 -- at a hundred ticks a second and more
    c.clock, S.tick, tick = ms, tick, tick + 1
    if S.mayFlash() then began = began + 1 end
  end
  assert(began == 6, began)
end)

test("an explosion of the mod's own may be put anywhere, and shakes", function()
  local c = client()
  c.env.Slopify.setLevel(100)
  c.draw(1)
  c.env.Slopify.addBlast(1500.25, 1500.75, 80.5, 400.5, false)
  local shaken = false
  for t = 2, 12 do shaken = c.draw(t).shake ~= nil or shaken end
  assert(shaken)
end)

test("a frame has no more of a kind than btm takes, and flakes land and sink", function()
  local c = only()
  local S = c.env.Slopify
  c.draw(1)
  assert(S.room("puffs", 2000) == 2000 and S.room("puffs", 100) == 48 and S.room("puffs", 5) == 0)
  c.draw(2)
  assert(S.room("puffs", 5) == 5)
  S.keep("puffs", 400)
  assert(S.room("puffs", 2000) == 2048 - 400 - 5 and S.room("puffs", 9) == 0 and S.room("puffs", 400, true) == 400)
  S.keep("puffs", 0)
  S.flake(1500, 1500, 130, 1, 0, 1, 4, 150, 1, 0, 0)
  local last
  for t = 3, 145 do
    local p = c.draw(t).shard[1]
    assert(p[4] == 4 and (not last or p[3] <= last), "it only sinks")
    if t == 100 then assert(p[3] == 70) end
    last = p[3]
  end
  assert(#c.draw(160).shard == 0)
end)

test("the level is what was saved, else the setting", function()
  local function level(o) return client(o).env.Slopify.level end
  assert(level() == 50 and level {settings = {0}} == 0 and level {settings = {100}} == 100)
  assert(level {settings = {20}, saved = "slop 1 level=80 glow=0"} == 80)
  for _, junk in ipairs {"", "junk", "slop 2 level=3", "slop 1 level=x", "slop 1", ("x"):rep(4096)} do
    assert(level {settings = {20}, saved = junk} == 20, junk)
  end
  assert(level {saved = "slop 1 level=999"} == 101)
  -- a btm that can't save, nor shake
  local c = client {old = true}
  local x0, _, y, _, drawn = opened(c)
  assert(c.input("down", x0, y, LEFT) and c.input("up", x0, y, LEFT) and c.env.Slopify.level == 0 and find(drawn, "shake"))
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
    c.env.Slopify.setLevel(level)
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

test("shadows and crisp pixels are asked for in every frame, the latter unless switched off", function()
  for _, level in ipairs {0, 50, 100} do
    local c = client {settings = {level}}
    for t = 1, 3 do
      local f = c.draw(t)
      assert(f.shadows[1] > 0 and f.crisp == true)
    end
    c.env.Slopify.off.crisp = true
    assert(c.draw(4).crisp == nil)
  end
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
  c.env.Slopify.setLevel(0)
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

-- ---- wreckage, lens flares and the drop

local function bang(id, x, size) return {id = id, x = x, z = 1500, h = 72, frame = 0, size = size, splash = false} end

test("a unit that dies flies to pieces, which fall, bounce, lie and are gone", function()
  local before = 0
  for _, level in ipairs {0, 100} do
    local c = only("70_wreckage")
    c.env.Slopify.setLevel(level)
    c.boats = {land {id = 5, type = 2, x = 1500}}
    for t = 1, 3 do assert(#c.draw(t).shard == 0) end
    c.deaths, c.boats, c.explosions = c.boats, {}, {bang(1, 1500, 40)}
    local f = c.draw(4)
    local count = #f.shard
    assert(count > 20 and count > before, count)
    before = count
    for t = 5, 130 do
      f = c.draw(t)
      for _, p in ipairs(f.shard) do assert(p[3] >= 69.9 - p[4], "under the ground") end
      if t == 14 then c.explosions = {} end
    end
    assert(#f.shard > 5)
    local still = c.draw(131)
    for i, p in ipairs(still.shard) do assert(p[3] <= 70 and p[4] == f.shard[i][4] and p[1] == f.shard[i][1], "at rest") end
    same(still, c.draw(131, {1100, 1040}), -100, -40)
    assert(#c.draw(600).shard == 0)
  end
end)

test("a large explosion throws up earth, but not over water, in the air or as a splash; shards sink", function()
  local function thrown(e)
    local c = only("70_wreckage")
    c.draw(1)
    c.explosions = {e}
    return #c.draw(2).shard, c
  end
  local n, c = thrown(bang(1, 1500, 200))
  assert(n > 10 and thrown(bang(1, 1500, 40)) == 0)
  local high, wet = bang(1, 1500, 200), bang(1, 1500, 200)
  high.h, wet.splash = 200, true
  assert(thrown(high) == 0 and thrown(wet) == 0)
  -- west of 500 the ground is under water
  c.env.Slopify.shard(510, 1500, 80, -2, 0, 1, 4, 300, 1, 1, 1, 0)
  for t = 3, 60 do c.draw(t, {0, 1000}) end
  for _, p in ipairs(c.draw(61, {0, 1000}).shard) do assert(p[1] > 128 + 499, "it lies on the water") end
end)

test("lens flares: big guns, lasers at both ends, explosions, the D-gun; brief, and the strongest 64", function()
  local c = only("88_lensflares")
  c.draw(9)
  c.shots = {shot {tick = 10, weapon = 4}}
  assert(#c.draw(10).flare == 0, "a machine gun")
  c.shots = {shot {tick = 11, weapon = 3}}
  assert(#c.draw(11).flare == 1)
  c.shots = {shot {tick = 12, kind = 0, weapon = 7, x = 1600, color = 255}}
  local f = c.draw(12).flare
  assert(#f == 3 and f[3][5] > f[3][6], "the gun's, and the beam's in its red")
  c.shots = {shot {tick = 5, kind = 3, weapon = 99}}
  assert(#c.draw(30).flare == 1, "the D-gun")
  c.shots = {}
  c.explosions = {bang(1, 1500, 200)}
  assert(#c.draw(31).flare == 1)
  c.explosions = {}
  assert(#c.draw(80).flare == 0)
  for i = 1, 200 do c.explosions[i] = bang(10 + i, 1100 + i * 5, i == 77 and 390 or 100) end
  f = c.draw(81).flare
  local largest = 0
  for _, p in ipairs(f) do largest = math.max(largest, p[3]) end
  assert(#f == 64 and largest > c.env.Slop(85, 190) * 3, "the largest is among them")
end)

-- A match with a commander, of type 9, and trees around it.
local function start(off, x)
  local c = client(off)
  c.boats = {land {id = 7, type = 9, x = x or 1900, z = 1500, h = 70}, land {id = 8, type = 2, x = 1300, z = 1300}}
  for i = 1, 60 do
    local cx, cz = 90 + i % 10 * 6, 78 + i // 10 * 6
    c.features[i] = {type = i % 7 == 0 and 2 or 1, cx = cx, cz = cz, x = cx * 16 + 8, z = cz * 16 + 8, h = 70}
  end
  return c
end

test("a commander falls ever faster, and its impact fells the trees near first; they stay down", function()
  for _, level in ipairs {0, 50, 100} do
    local c = start()
    c.env.Slopify.setLevel(level)
    local last, step, hit, f = nil, 0, nil, nil
    for t = 1, 70 do
      f = c.draw(t)
      local up = f.lift[7]
      assert(not f.lift[8], "only commanders")
      if up then
        if last then
          assert(last - up >= step - 1e-6, "slower")
          step = last - up
        else
          assert(up > 2 * 1080, "from above the screen")
        end
        last = up
      elseif not hit then
        hit = t
        assert(#f.ring > 0 and #f.puff > 60 and #f.shard > 60 and #f.flare > 0 and #f.topple == 0,
          table.concat({#f.ring, #f.puff, #f.shard, #f.flare, #f.topple}, " "))
      end
      if hit then assert(f.crater) else assert(not f.crater and #f.topple == 0) end
    end
    assert(hit >= 45 and hit <= 60, hit)
    local first = c.draw(hit + 12)
    f = c.draw(hit + 90)
    assert(#f.topple > #first.topple and #first.topple > 0, #first.topple .. " to " .. #f.topple)
    for _, p in ipairs(f.topple) do
      assert(p[3] > .9, "down")
      local x, z = p[1] * 16 + 8 - 1900, p[2] * 16 + 8 - 1500
      assert((x * math.cos(p[4]) + z * math.sin(p[4])) / math.sqrt(x * x + z * z) > .95, "away from the blast")
    end
    local count = #f.topple
    -- a tree that is reclaimed is left alone, and so is another thing in its place
    local gone = 0
    for i, tree in ipairs(c.features) do
      if tree.type == 1 and tree.cx == f.topple[1][1] and tree.cz == f.topple[1][2] then gone = i end
    end
    table.remove(c.features, gone)
    for t = hit + 91, hit + 125 do f = c.draw(t) end
    assert(#f.topple == count - 1 and f.crater)
    f = c.draw(20000)
    f = c.draw(20001)
    assert(f.crater and #f.topple == count - 1 and not f.shake and #f.puff == 0)
  end
end)

-- Its light would flash if it flickered: the smallest view, and a fiftieth of its light counts
test("the light of a drop doesn't flash more than 3 times a second, nor with several commanders", function()
  for _, level in ipairs {0, 50, 100, 101} do
    for many = 1, 4, 3 do
      for _ = 1, 4 do
        local c = start()
        c.width, c.height = 640, 480
        c.env.Slopify.setLevel(level)
        for i = 2, many do c.boats[#c.boats + 1] = land {id = 20 + i, type = 9, x = 1100 + 90 * i, z = 1350, h = 70} end
        local most, all = flashes(c, 170, function() end, .02)
        assert(most <= 3 and all > 0, level .. ": " .. most .. " of " .. all)
      end
    end
  end
end)

test("the light of a drop's fire swells slowly and never flickers, and is as bright on the whole as without", function()
  for _, level in ipairs {0, 100} do
    local c = start()
    c.env.Slopify.setLevel(level)
    local light, now, last, sum, n = c.env.Slopify.light, nil, nil, 0, 0
    c.env.Slopify.light = function(x, y, radius, r, g, ...)
      if r > 0 and math.abs(r - 2 * g) < 1e-9 then now = r end                 -- the fire's is the only one of that colour
      return light(x, y, radius, r, g, ...)
    end
    for t = 1, 60 do
      now = nil
      if c.draw(t).lift[7] and now then                              -- while it falls
        assert(not last or math.abs(now - last) < .02 * 2.2, "a flicker")
        last, sum, n = now, sum + now, n + 1
      end
    end
    assert(n > 45 and math.abs(sum / n - 2.2) < .03, n .. " ticks, " .. sum / n)
  end
end)

test("in a dense forest a drop fells the 200 nearest trees", function()
  local c = start()
  c.env.Slopify.setLevel(100)
  c.features = {}
  for i = 0, 1599 do
    local cx, cz = 98 + i % 40, 73 + i // 40
    c.features[i + 1] = {type = 1, cx = cx, cz = cz, x = cx * 16 + 8, z = cz * 16 + 8, h = 70}
  end
  local f
  for t = 1, 130 do f = c.draw(t) end
  local far = 0
  for _, p in ipairs(f.topple) do far = math.max(far, math.sqrt((p[1] * 16 + 8 - 1900) ^ 2 + (p[2] * 16 + 8 - 1500) ^ 2)) end
  assert(#f.topple == 200 and far < 16 * 9, #f.topple .. " " .. far)
end)

test("no drop in a loaded match, later on, or when it is off; one that walks off lands at once", function()
  local c = start {startTick = 900}
  assert(not next(c.draw(900).lift) and not next(c.draw(901).lift))
  c = start {["72_drop"] = true}
  assert(not next(c.draw(1).lift))
  c = start()
  local later = c.boats[1]
  c.boats = {c.boats[2]}
  for t = 1, 40 do c.draw(t) end
  c.boats = {later}
  assert(not next(c.draw(41).lift))
  c = start()
  for t = 1, 10 do c.draw(t) end
  local at
  for t = 11, 30 do
    c.boats[1].x = c.boats[1].x + 4
    local f = c.draw(t)
    if f.crater and not at then at = f.crater end
  end
  assert(at and math.abs(at[1] - (128 + 900)) > 20, "it lands where it is")
end)

test("a drop into water has a splash and rings, but no crater, earth or felled trees", function()
  local c = start({}, 300)
  local rings = 0
  for t = 1, 100 do
    local f = c.draw(t, {0, 1000})
    rings = rings + #f.ring
    assert(not f.crater and #f.topple == 0)
    if t > 60 then assert(#f.puff > 0) end
    if t > 95 then assert(#f.shard == 0, t .. ": " .. #f.shard .. " " .. #f.puff) end
  end
  assert(rings > 0)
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
for _, level in ipairs {0, 50, 100, 101} do
  for run = 1, 2 do
    long("a huge battle at level " .. level .. " keeps to the limits, run " .. run, function()
      local c = client()
      c.env.Slopify.setLevel(level)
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
  local highest = 0           -- with the garbage, the test's own too
  c.bare = true
  for t = 1, 10000 do
    battle(c, t)
    if t % 100 == 0 then c.env.Slopify.setLevel(t // 100 * 37 % 102) end
    counted = t % 10 == 0       -- the runs above count every frame
    c.draw(t)
    highest = math.max(highest, collectgarbage("count") - empty)
    if t % 500 == 0 then
      c.frame = nil
      c.env.Slopify.setLevel(100)
      collectgarbage()
      local used = collectgarbage("count") - empty     -- the test's own shots and boats too
      peak.memory = math.max(peak.memory, used)
      if t == 1500 then early = used end
      if t > 1500 then assert(used < early * 1.1 + 20, "memory grew from " .. early .. " to " .. used .. " KiB") end
    end
  end
  counted = true
  peak.memory = highest
  assert(highest < ARENA * .85, "too much for the arena: " .. highest)
end)

long("300 land units drive for 10000 ticks", function()
  local c = only("64_tracks", "66_shadows")
  c.env.Slopify.setLevel(100)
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

-- ---- Files of tests
--
-- tools/tests/<name>.lua is run with one table, and calls its `test` and `long` (a part of its own) as this file does. Its rows are made
-- with shot, boat (type 1 to 9 of the UnitDefs above; h is the height) and land. client(off, setup) has all scripts but those of the set `off`,
-- only({"75_nuke"}, setup) just the ones that are always on and those named; setup(env, c) may add to the fake before they load. c.draw(tick,
-- {scrollX, scrollZ}) runs a frame with c.shots, c.explosions, c.boats (all units), c.features, c.deaths and c.hits (these two for one
-- frame), and gives what was asked of Fx, c.panel() a "drawscreen".
local kit = {peak = peak, test = test, long = long, client = client, shot = shot, boat = boat, land = land, battle = battle, same = same, limited = limited,
  brightness = brightness, finite = finite}
function kit.only(names, setup)
  local off = {}
  for _, f in ipairs(FILES) do off[f] = true end
  for _, f in ipairs(ALWAYS) do off[f] = nil end
  for _, f in ipairs(names) do off[f] = nil end
  return client(off, setup)
end
function kit.count(on) counted = on end        -- whether the instructions of the next frames are counted, which is slow
for _, name in ipairs(TESTS) do
  local f = io.open("tools/tests/" .. name .. ".lua", "rb")
  if f then
    local text = f:read("a")
    f:close()
    file = name
    parts[#parts + 1] = {file = name}
    local ok, e = pcall(function() assert(load(text, "@tools/tests/" .. name .. ".lua"))(kit) end)
    if not ok then test(name .. ": the file itself", function() error(e, 0) end) end
  end
end
file = nil

if PART then
  local failed, ran = false, false
  for i, part in ipairs(parts) do
    if tonumber(PART) == i or part.file == PART then
      for k, t in ipairs(part) do
        if k % SLICES == SLICE % SLICES then
          math.randomseed(i, k)       -- the same in any slice
          local ok, e = xpcall(t[2], debug.traceback)
          counted, ran = true, true
          print((ok and "ok    " or "FAIL  ") .. t[1])
          if not ok then failed = true print(e) end
        end
      end
    end
  end
  if not ran then failed = true print("FAIL  no such tests: " .. PART) end
  print(string.format("PEAK %d %d %d %d %d %d %d %d %d", peak.light, peak.ring, peak.wake, peak.puff, peak.mark, peak.shard, peak.flare, peak.firings, peak.memory // 1))
  print(failed and "FAILED" or "PASSED")
  os.exit(not failed)
end

local interpreter = arg[-1]
local windows = package.config:sub(1, 1) == "\\"
local running, passed, jobs = {}, 0, {}
for i, part in ipairs(parts) do
  local slices = math.max(1, math.ceil(#part / MOST_TESTS))
  for k = 1, slices do jobs[#jobs + 1] = string.format('"%s" "%s" %d %d %d 2>&1', interpreter, arg[0], i, k, slices) end
end
local AT_ONCE = math.max(2, (tonumber(os.getenv("NUMBER_OF_PROCESSORS")) or 8) - 1)
local function start(i)
  if jobs[i] then running[i] = assert(io.popen(windows and '"' .. jobs[i] .. '"' or jobs[i])) end
end
for i = 1, AT_ONCE do start(i) end
local most = {0, 0, 0, 0, 0, 0, 0, 0, 0}
for i = 1, #jobs do
  -- a part that dies says neither PASSED nor FAILED, and so fails
  local said = false
  for line in running[i]:lines() do
    local k = 0
    if line:find("^PEAK ") then
      for v in line:gmatch("%d+") do k = k + 1 most[k] = math.max(most[k], tonumber(v)) end
    elseif line == "PASSED" then passed, said = passed + 1, true
    elseif line == "FAILED" then said = true
    else print(line) end
  end
  running[i]:close()
  if not said then print("DIED  " .. jobs[i]) end
  start(i + AT_ONCE)
end
print(string.format("%d of %d parts passed. Most in a frame: %d lights, %d rings, %d wakes, %d puffs, %d marks, %d shards, %d lens flares; most in a call: %dk of 1000k instructions; at most %d KiB of memory",
  passed, #jobs, table.unpack(most)))
os.exit(passed == #jobs)
