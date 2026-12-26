-- With a btm that runs the mod's shaders: what the steps are sent must say what the effects asked for, and the painter must do all of it when
-- one of them doesn't run.
local kit = ...
local test, long = kit.test, kit.long

local function client(setup, looks)
  return kit.client({stock = true, old = true, shaders = true, looks = looks}, setup)
end
local function numbers(bytes)
  local out = {}
  for i = 1, #(bytes or "") // 4 do out[i] = string.unpack("<f", bytes, i * 4 - 3) end
  return out
end
local function step(c, name) return c.sent[name .. ".wgsl"] and numbers(c.sent[name .. ".wgsl"]), c.shapes[name .. ".wgsl"] end
-- What a list of columns says: a row for each thing, with its call's number last.
local function rows(v, columns)
  local out = {x = v[1], y = v[2]}
  for call = 1, v[3] do
    local first, n, start, number = v[call * 4 + 1], v[call * 4 + 2], v[call * 4 + 3], v[call * 4 + 4]
    assert(first == #out)
    local long = (n + 3) // 4 * 4
    for i = 1, n do
      local row = {}
      for k = 1, columns do row[k] = v[start * 4 + (k - 1) * long + i] end
      row[columns + 1] = number
      out[#out + 1] = row
    end
  end
  return out
end
local function near(a, b) return math.abs(a - b) < 1e-4 end
-- What a script asks Paint for in a frame's "draw2".
local function asks(c, fn) c.env.Slopify.on("draw2", "test", fn) end
local function quiet(c) for _, name in ipairs {"water", "nature", "glow", "shadows"} do c.env.Slopify.off[name] = true end end
local function painted(c)
  for k in pairs(c.kinds) do if k:find("/images") or k:find("/circle") or k:find("/dots") then return k end end
end

test("shaders: the steps are those that the mod is packed with", function()
  local c = client()
  c.draw(1) c.draw(2)
  for name in pairs(c.states) do assert(c.asked[name], name .. " is packed and not asked after") end
end)

test("shaders: a light goes to its step with its place, height, reach and colour, the strongest first", function()
  local c = client()
  quiet(c)
  asks(c, function() c.env.Paint.lights({128 + 300, 128 + 100}, {32 + 200, 32 + 50}, {40, 40}, {.5, 1}, {.2, .5}, {.1, .25}, {6, 90}, 2) end)
  c.draw(1) c.draw(2)
  local v, n = step(c, "lights")
  assert(n == 2)
  for i, want in ipairs {100, 50, 90, 40, 1, .5, .25, 0, 300, 200, 6, 40, .5, .2, .1, 0} do assert(near(v[i], want), i .. ": " .. v[i]) end
  assert(not c.sent["lit.wgsl"] and not painted(c), "the painter drew it too")
end)

test("shaders: smoke has its place, height, size and thickness", function()
  local c = client()
  quiet(c)
  asks(c, function()
    local x, r = {}, {}
    for i = 1, 300 do x[i], r[i] = 200 + i, i <= 192 and 40 or 8 end
    c.env.Paint.puffs(x, 200, 77, r, .5, .6, .5, .4, 3, 300)
    c.env.Paint.puffs({500}, {210}, {5}, {9}, {.25}, {1}, {1}, {1}, {4}, 1)
  end)
  c.draw(1) c.draw(2)
  local v, n = step(c, "puffs")
  local l = rows(v, 9)
  assert(n == 301 and #l == 301 and l.x == 128 and l.y == 32)
  for i = 1, 300 do assert(l[i][1] == 200 + i and l[i][2] == 200 and l[i][3] == 77 and l[i][4] == (i <= 192 and 40 or 8) and l[i][5] == .5) end
  assert(l[301][1] == 500 and l[301][4] == 9 and l[301][5] == .25)
end)

test("shaders: rings have steps of their own, the last step moves what shakes, and the camera stays", function()
  local c = client()
  quiet(c)
  c.camera = {1000, 1000}
  local P = c.env.Paint
  asks(c, function()
    P.ring(228, 132, 90, 30, 7)
    P.hazes({328}, {232}, {80}, {50}, {1.5}, 1)
    P.shake(6, -4, .02)
  end)
  c.draw(1) c.draw(2) c.draw(3)
  local v, n = step(c, "rings")
  assert(n == 1 and v[1] == 100 and v[2] == 100 and v[3] == 90 and v[4] == 30 and v[5] == 7)
  v, n = step(c, "heat")
  local l = rows(v, 5)
  assert(n == 1 and l[1][1] == 328 and l[1][3] == 80 and l[1][5] == 1.5)
  v = step(c, "last")
  assert(#v == 52 and v[23] == 1, "the last step isn't told of the shake")
  v = {table.unpack(v, 49)}
  -- it is made larger by as much as it takes to hide the edges
  local part = math.sqrt(v[1] ^ 2 + v[2] ^ 2)
  assert(part < 1 and part > .9 and near(math.atan(v[2], v[1]), .02) and v[3] == (c.width - 128) / 2 + 6 and v[4] == (c.height - 64) / 2 - 4)
  assert(#c.moves == 0, "the camera moved")
  assert(not painted(c), painted(c))
end)

test("shaders: marks and stains go to different steps, and craters to the light too", function()
  local c = client()
  quiet(c)
  local P = c.env.Paint
  asks(c, function()
    P.marks("tread", {200}, {200}, {210}, {200}, {4}, {.5}, {.6}, 1)
    P.mark("crater", 300, 300, 0, 0, 20, 0, .8)
    P.mark("scorch", 400, 300, 0, 0, 30, 0, .7)
    c.env.Slopify.light(300, 300, 60, 1, 1, 1, 20)
  end)
  c.draw(1) c.draw(2)
  local l = rows(step(c, "marks"), 7)
  assert(#l == 2 and l[1][8] == 0 and l[1][3] == 210 and l[2][8] == 3 and l[2][5] == 20)
  l = rows(step(c, "stains"), 4)
  assert(#l == 1 and l[1][1] == 400 and l[1][3] == 30 and near(l[1][4], .7) and l[1][5] == 0)
  assert(c.shapes["dents.wgsl"] == 1 and c.sent["land.wgsl"])
end)

test("shaders: only the steps that a frame needs are sent", function()
  local c = client()
  quiet(c)
  for t = 1, 60 do c.draw(t) end
  local have = {}
  for name in pairs(c.sent) do have[#have + 1] = name end
  table.sort(have)
  assert(table.concat(have, " ") == "last.wgsl shade.wgsl shape.wgsl tags.wgsl water.wgsl", table.concat(have, " "))
end)

test("shaders: what is worked out once for a map is worked out again when its pictures were made anew", function()
  local c = client()
  quiet(c)
  c.camera = {1000, 1000}
  c.draw(1)
  assert(c.sent["tile.wgsl"] and c.sent["relief.wgsl"] and c.sent["floor.wgsl"])
  for t = 2, 60 do c.draw(t) end
  assert(not c.sent["relief.wgsl"] and not c.sent["shore.wgsl"] and not c.sent["floor.wgsl"])
  c.camera = {1003, 1000}
  c.draw(61) c.draw(62)
  assert(not c.sent["relief.wgsl"])
  c.pictures.relief = 2
  c.draw(63)
  assert(c.sent["relief.wgsl"] and c.sent["floor.wgsl"])
  c.draw(64)
  assert(c.sent["shore.wgsl"] and not c.sent["relief.wgsl"])
  for t = 65, 120 do c.draw(t) end
  c.pictures.floor = 2
  c.draw(121)
  assert(c.sent["floor.wgsl"] and not c.sent["relief.wgsl"])
end)

for _, why in ipairs {"unavailable", "off", "failed", "slow", "waiting"} do
  test("shaders: with one step " .. why .. ", the painter does it all", function()
    local c = client()
    quiet(c)
    c.states["lit.wgsl"] = why
    asks(c, function()
      c.env.Slopify.light(228, 82, 40, 1, .5, .25, 90)
      c.env.Paint.ring(228, 132, 90, 30, 7)
    end)
    c.draw(1) c.draw(2)
    assert(not next(c.sent) and painted(c) and not c.env.Slopify.shaded())
    -- and the steps take over when all of them run
    c.states["lit.wgsl"], c.kinds = "on", {}
    c.draw(3) c.draw(4)
    assert(c.sent["lights.wgsl"] and c.sent["rings.wgsl"] and not painted(c))
  end)
end

test("shaders: the water's steps draw where the view has water or a coast, and not at all where it has none", function()
  local shore = 1500
  local c = client(function(env)
    env.Map.size = function() return 400, 180, 75 end        -- cells: 6400 by 2880 pixels, with a lake in the last columns too
    env.Map.height = function(x, z)
      assert(x >= 0 and z >= 0 and x < 6400 and z < 2880, "past the map's edge")
      return (x < shore or x >= 6300) and 20 or 100
    end
  end)
  for _, name in ipairs {"nature", "glow", "shadows"} do c.env.Slopify.off[name] = true end
  c.camera = {1200, 1000}
  for t = 1, 100 do c.draw(t) end
  local v, n = step(c, "caustics")
  assert(n and n > 0)
  local wide, area = 0, 0
  for i = #v - n * 4 + 1, #v, 4 do
    assert(v[i] >= 0 and v[i + 1] >= 0 and v[i] + v[i + 2] <= c.width - 128 and v[i + 1] + v[i + 3] <= c.height - 64)
    assert(v[i] == 0)
    wide, area = math.max(wide, v[i + 2]), area + v[i + 2] * v[i + 3]
  end
  assert(wide >= shore - 1200 + 50 and wide <= shore - 1200 + 144, wide)
  assert(area == wide * (c.height - 64), "a row is missing or there twice")
  c.camera = {2000, 1000}
  c.draw(101) c.draw(102)
  for _, name in ipairs {"web", "surf", "waves", "caustics", "around"} do assert(not c.sent[name .. ".wgsl"], name) end
  assert(c.sent["water.wgsl"], "the other steps draw on what it gives")
  c.camera = {6400 - (c.width - 128), 1000}
  c.draw(103) c.draw(104)
  assert(c.sent["caustics.wgsl"], "the water at the map's far side is missing")
end)

test("shaders: an explosion's light has the place and the size of the game's own by its age, and a splash has none", function()
  local off = {stock = true, old = true, shaders = true, looks = true}
  for _, f in ipairs {"10_flares", "30_glow", "62_smoke", "64_tracks", "68_debris", "70_wreckage", "71_casings", "73_jets", "74_hitmarkers", "75_nuke", "76_combo",
    "77_haze", "79_nanolathe", "88_lensflares"} do off[f] = true end
  local c = kit.client(off, function(env, c)
    env.View.projectiles = function(columns)
      local v = {n = 0}
      for _, k in ipairs(columns) do v[k] = {} end
      return v
    end
    env.View.explosions = function(columns)
      local v = {n = #c.explosions}
      for _, k in ipairs(columns) do
        v[k] = {}
        for i, e in ipairs(c.explosions) do v[k][i] = e[k == "y" and "h" or k] end
      end
      return v
    end
  end)
  c.env.Slopify.off.nature = true
  c.camera = {1000, 1000}
  local function burst(id, x, picture) return {id = id, x = x, z = 1300, h = 80, frame = 0, size = 90, splash = picture == 0, picture = picture} end
  c.explosions = {burst(1, 1200, 12), burst(2, 1300, 4), burst(3, 1400, 0)}
  local function lights()
    local v = step(c, "tags")
    local first = 12 + v[44]
    assert(v[first * 4 + 1] == 128 and v[first * 4 + 2] == 32)
    local list = {}
    for i = 1, v[47] do list[i] = {table.unpack(v, (first + i) * 4 + 1, (first + i) * 4 + 4)} end
    return list
  end
  c.draw(1)
  c.draw(2)
  local l = lights()
  assert(#l == 2, #l)
  table.sort(l, function(a, b) return a[1] < b[1] end)
  assert(l[1][1] == 200 and l[1][2] == 260 and l[1][3] == 60 and l[1][4] == 0)
  assert(l[2][1] == 300 and l[2][3] == 60 and l[2][4] == 189)
end)

-- A battle in which the shaders take as long as `takes` says for a level and a second; btm's own count of it, which must stay under 3 s.
-- `limit` is what btm says that they may take, or "old" for a btm that doesn't say it; that one and one that can't tell yet allow 10 ms.
local function paced(seconds, takes, limit)
  local c = client(function(env) if limit == "old" then env.Shader.limit = nil end end)
  local allowed = type(limit) == "number" and limit or 10
  c.limit = type(limit) == "number" and limit or nil
  quiet(c)
  local N, off, most, levels = c.env.Slopify, 0, 0, {}
  c.draw(1)
  local level, clock = N.level_of_shaders(), c.env.Client.time
  local before = clock()
  for tick = 2, seconds * 30 do
    c.sent = {}
    local ms = takes(level, tick / 30) * (1 + tick % 7 / 100)
    c.took = ms
    c.draw(tick)
    local now = clock()
    if next(c.sent) then
      off = math.max(0, off + (ms > allowed and 1 or -1) * math.min(250, now - before))
      most = math.max(most, off)
    end
    before = now
    level = N.level_of_shaders()
    if levels[#levels] ~= level then levels[#levels + 1] = level end
  end
  return level, most / 1000, levels
end

test("shaders: on a btm that doesn't say what they may take, they get less work as btm counts it, and more again when there is room", function()
  -- a time just under what btm allows is no reason, whatever the level
  local level, most, levels = paced(20, function(l) return l == 1 and 12 or 9 end, "old")
  assert(level == 2 and #levels <= 3 and most < 1.4, #levels)
  level, most, levels = paced(8, function(l) return ({22, 14, 9, 5})[l] or 4 end, "old")
  assert(level == 3 and #levels == 2 and most < 1.5, most)
  -- what was too much is tried again ever later
  level, most, levels = paced(300, function(l) return ({22, 14, 9, 5})[l] or 4 end, "old")
  assert(#levels < 14 and most < 1.6, #levels)
  -- one heavy moment
  level, most, levels = paced(30, function(_, t) return t > 5 and t < 5.8 and 40 or 6 end, "old")
  assert(level == 1 and #levels == 2 and most < 1)
  level = paced(30, function() return 2 end, "old")
  assert(level == 1)
end)

test("shaders: btm never has to switch them off, however long they take", function()
  -- each level less, but not enough until the dearest have gone
  for _, case in ipairs {{"old", 26, 2.4}, {10, 26, 2.4}, {20, 52, 4.8}} do
    local _, most, seen = paced(60, function(l) return case[2] - case[3] * l end, case[1])
    assert(math.max(table.unpack(seen)) == 7 and most < 3, case[1] .. ", " .. most .. ": " .. table.concat(seen, " "))
  end
  -- the painter's dots, while nothing is enough
  for _, limit in ipairs {"old", 10, 20} do
    local last, worst, levels = paced(400, function() return limit == 20 and 28 or 14 end, limit)
    assert(worst < 3, worst)
    assert(last >= 9 and levels[#levels] >= 9)
  end
end)

-- The rule of the old FX version, in its own numbers: levels from 0 to 3. The first three measures of a level are still those of the last one.
local function fx_pace(most)
  local p = {level = 0, mean = 0, seen = 0, failed = 0}
  return function(ms)
    if p.seen < 0 then
      p.seen = p.seen + 1
      return p.level
    end
    p.mean = p.seen == 0 and ms or p.mean * .8 + ms * .2
    p.seen = p.seen + 1
    if p.seen >= 8 and p.mean > most and p.level < 3 then
      p.failed, p.level, p.seen = p.failed + 1, p.level + 1, -3
    elseif p.seen >= 150 << math.min(p.failed, 6) and p.mean < most / 3 and p.level > 0 then
      p.level, p.seen = p.level - 1, -3
    end
    return p.level
  end
end

test("shaders: where btm says what they may take, the level is the FX version's at every measure", function()
  local fights = {
    -- a heavy moment at the start, then a fight, then calm
    function(l, t) return t > 1 and t < 2.5 and ({26, 20.5, 14, 9})[l] or t < 40 and ({15, 12, 10, 9})[l] or ({5, 4, 3, 3})[l] end,
    function(l) return ({30, 24, 21, 12})[l] end,
    function(l, t) return ({12, 9, 7, 6})[l] * (1 + .9 * math.sin(t / 3)) end,
    function(l) return ({9, 8, 7, 6})[l] end,
  }
  for i, takes in ipairs(fights) do
    for _, limit in ipairs {10, 20} do
      local c = client()
      quiet(c)
      c.limit = limit
      c.draw(1)
      local fx, changes, level, before = fx_pace(limit * .98), 0, 1, {1, 1, 1}
      for tick = 2, 3000 do
        c.took = takes(before[1], tick / 30) * (1 + tick % 7 / 1000)
        before = {before[2], before[3], level}
        local want = c.took and fx(c.took) + 1
        c.draw(tick)
        local now = c.env.Slopify.level_of_shaders()
        if now > 4 then break end          -- past the FX version's lowest, for btm's sake
        assert(now == want, ("fight %d at %d ms, tick %d: level %d, not %d"):format(i, limit, tick, now, want))
        changes, level = changes + (now ~= level and 1 or 0), now
      end
      if i == 1 and limit == 20 then assert(changes >= 2, changes) end
      if i == 4 and limit == 20 then assert(level == 1 and changes == 0) end
    end
  end
  -- btm can't say it before its first frame: a time over 10 ms is no reason yet
  local c = client()
  quiet(c)
  for tick = 1, 240 do
    c.took, c.limit = 15 + tick % 7 / 10, tick > 12 and 20 or nil
    c.draw(tick)
  end
  assert(c.env.Slopify.level_of_shaders() == 1)
end)

test("shaders: nothing is known of an adapter that can't be timed", function()
  local c = client()
  quiet(c)
  c.draw(1)
  local first = c.env.Slopify.level_of_shaders()
  for tick = 2, 900 do c.draw(tick) end
  assert(c.env.Slopify.level_of_shaders() == first)
end)

test("shaders: a zoomed or scaled view has them too", function()
  for _, zoomed in ipairs {{"zoom", .28, 3712, 2096}, {"zoom", 2, 448, 352}, {"scale", 1.5, 896, 704}} do
    local c = client(function(env)
      local state = env.UI.state
      env.UI.state = function() local s = state() s[zoomed[1]], s.viewW, s.viewH = zoomed[2], zoomed[3], zoomed[4] return s end
    end)
    quiet(c)
    c.camera = {1000, 1000}
    local x, y = 128 + zoomed[3] - 20, 32 + zoomed[4] - 20
    asks(c, function() c.env.Paint.ring(x, y, 90, 30, 7) c.env.Paint.shake(20, 20, 0) end)
    c.draw(1) c.draw(2)
    local v = step(c, "rings")
    assert(#c.moves == 0 and not painted(c) and near(v[1], zoomed[3] - 20) and near(v[2], zoomed[4] - 20))
  end
end)

test("shaders: a mod packed without them, or on an older btm, uses the painter", function()
  for _, old in ipairs {function(s) s.state = function() error("the mod has no shader last.wgsl") end end, function(s) s.version = nil end, function(s) s.version = function() return 2 end end} do
    local c = client(function(env) old(env.Shader) end)
    for t = 1, 20 do kit.battle(c, t) c.draw(t) end
    assert(not next(c.sent) and painted(c))
  end
end)

test("looks: trees sway and fall and a unit is lifted by btm, or by the painter when it can't", function()
  for _, state in ipairs {"on", "unavailable"} do
    local c = client(nil, state)
    quiet(c)
    local P = c.env.Paint
    c.features = {}
    for i = 0, 5 do c.features[i + 1] = {type = 1, cx = 70 + i, cz = 70, x = 1128 + 16 * i, h = 80, z = 1128} end
    asks(c, function()
      P.wind(2, .4)
      P.topples({70}, {70}, {.9}, {1.5}, {.5}, 1)
      P.lift(7, 120)
    end)
    local swayed = 0
    for t = 1, 40 do
      c.draw(t)
      for id, look in pairs(c.looks) do
        if look and type(look) == "table" and look.bendX then
          assert(id ~= "70,70", "one that falls sways too")
          swayed = swayed + 1
        end
      end
    end
    if state == "on" then
      assert(swayed > 40 and near(c.looks["70,70"].lean, .9) and near(c.looks["70,70"].toward, 1.5) and c.looks["70,70"].tint > .3 and c.looks["70,70"].solid == 1 and c.looks[7].up == 120)
    else
      assert(not next(c.looks), "looks for a renderer that has none")
    end
  end
end)

test("looks: a gust pushes the plants where the mod has no shaders, and nothing fails where nothing can be bent", function()
  for _, state in ipairs {"on", "unavailable"} do
    local c = kit.client({stock = true, old = true, looks = state})
    quiet(c)
    local P = c.env.Paint
    c.features = {{type = 1, cx = 70, cz = 70, x = 1128, h = 80, z = 1128}}
    local most, gusty = 0, false
    asks(c, function()
      P.wind(0, 0)
      local x, y = c.env.Slopify.screen(1128, 1128, 80)
      if gusty then P.gust(x - 60, y, 60, 50, 4) end
    end)
    for t = 1, 40 do
      gusty = t > 20
      c.draw(t)
      local look = c.looks["70,70"]
      local bent = look and math.abs(look.bendX or 0) + math.abs(look.bendY or 0) or 0
      assert(gusty or bent == 0, "it bends with no wind")
      most = math.max(most, bent)
    end
    assert((most > 1) == (state == "on"), most)
  end
end)

test("shaders: the pictures leave room under a mod's 768 MiB in a view of 3840 by 2160, and a step reads at most eight", function()
  local f = assert(io.open("shaders/steps.json", "rb"))
  local text = f:read("a")
  f:close()
  local own, total = {}, 0
  for line in text:match('"steps".*'):gmatch("[^\n]+") do
    local into, reads, n = line:match('"into": "(%w+)"'), line:match('"reads": "([^"]*)"') or "", 0
    for r in reads:gmatch("%S+") do
      n = n + 1
      if r:match("[^=]+$") == into then own[into] = true end
    end
    assert(n <= 8, line)
  end
  for line in text:match('"pictures".-\n  %],\n'):gmatch("{[^\n]+}") do
    local name, format = line:match('"name": "(%w+)"'), line:match('"format": "(%w+)"')
    local w, h = line:match('"size": %[(%d+), (%d+)%]')
    if not w then
      local part = tonumber(line:match('"size": "%a+/(%d+)"') or 1)
      w, h = math.ceil(3840 / part), math.ceil(2160 / part)
    end
    total = total + w * h * (format == "wide" and 8 or 4) * (own[name] and 2 or 1) * (line:find('"levels"') and 4 / 3 or 1)
  end
  assert(total > 2 ^ 28 and total < 700 * 2 ^ 20, total / 2 ^ 20)
end)

test("looks: with shadows by the shaders the models have no flat ones, and pictures keep theirs", function()
  local c = client(function(env) env.FeatureDefs[2].model = true env.FeatureDefs[2].footprintX, env.FeatureDefs[2].footprintZ, env.FeatureDefs[2].height = 2, 2, 20 end, "on")
  quiet(c)
  c.boats = {kit.boat {id = 7, x = 1500, z = 1500}}
  c.features = {{type = 1, cx = 90, cz = 90, x = 1440, h = 80, z = 1440}, {type = 2, cx = 95, cz = 90, x = 1520, h = 80, z = 1440}}
  asks(c, function()
    c.env.Paint.shadows(.8, 3, true)
    c.env.Paint.topples({90}, {90}, {1.3}, {.5}, {0}, 1)
  end)
  c.draw(1) c.draw(2) c.draw(3)
  assert(c.looks[7].shadow == 0 and c.looks["95,90"].shadow == 0 and not c.looks["90,90"].shadow and c.looks.shadows == nil)
  -- the tree that lies has a shape, and casts a shadow
  local v, n = step(c, "fallen")
  assert(n == 1 and v[1] == 440 and v[2] == 400 and v[3] == 80 and near(v[9], math.sin(1.3)))
  assert(c.shapes["cast.wgsl"] == 3, c.shapes["cast.wgsl"])
end)

test("looks: a fallen tree is as large as its picture in the game's files", function()
  local c = client(function(env)
    env.FeatureDefs[1].name, env.FeatureDefs[1].height = "Oak9", 40
    local file, free = env.Client.file, env.Image.free
    env.Client.file = function(path)
      if path == "features/green/trees.tdf" then return "[Oak9]\n{\nworld=green;\nFileName=Oaks;\n seqname = oak9;\n}\n[Oak8]\n{\nfilename=no;\n}\n" end
      return file and file(path)
    end
    env.Image.gaf = function(path, entry, frame)
      assert(path == "anims/Oaks.gaf" and entry == "oak9" and frame == 0, path)
      return 77
    end
    local size = env.Image.size
    env.Image.size = function(image) if image == 77 then return 52, 71 end return size(image) end
    env.Image.free = function(image) if image ~= 77 then free(image) end end
  end, "on")
  quiet(c)
  c.features = {{type = 1, cx = 90, cz = 90, x = 1440, h = 80, z = 1440}}
  asks(c, function() c.env.Paint.topples({90}, {90}, {1.3}, {.5}, {0}, 1) end)
  c.draw(1) c.draw(2) c.draw(3)
  local v, n = step(c, "fallen")
  assert(n == 1 and v[4] == 26 and v[8] == 71, v[4] .. " " .. v[8])
end)

for _, level in ipairs {0, 50, 101} do
  long("shaders: a huge battle at level " .. level .. " keeps to its limits", function()
    local c = client(nil, "on")
    c.env.Slopify.setLevel(level)
    local most, got = 0, {}
    for t = 1, 240 do
      kit.battle(c, t)
      c.draw(t)
      most = math.max(most, c.firings)
      for name, bytes in pairs(c.sent) do
        got[name] = true
        for _, v in ipairs(numbers(bytes)) do assert(v == v and math.abs(v) < 2 ^ 24 + 1, name) end
      end
      assert(not painted(c))
    end
    local p = kit.peak
    print(("      level %d: at most %dk instructions a frame of 4000k (frame %d, drawground %d, drawworld %d, draw %d, of 1000k each)")
      :format(level, most, p.frame, p.drawground, p.drawworld, p.draw))
    for _, name in ipairs {"lights", "rings", "puffs", "last", "water", "shade"} do assert(got[name .. ".wgsl"], name .. " got nothing") end
  end)
end
