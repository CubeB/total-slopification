-- Jet trails (lua/73_jets.lua). Type 4 of the fake units flies.
local T = ...
local test, land = T.test, T.land

local function jets(level)
  local c = T.only({"73_jets"})
  c.env.Slopify.setLevel(level or 0)
  return c
end
local function plane(t)
  local u = {id = 5, type = 4, x = 1200, z = 1500, h = 170, flying = true, speed = 200, health = 100, bank = 0}
  for k, v in pairs(t or {}) do u[k] = v end
  return land(u)
end
local function flyBy(c, u, from, to, dx, dz)
  local f
  for t = from, to do
    u.x, u.z = u.x + dx, u.z + dz
    f = c.draw(t)
  end
  return f
end
local function strongest(f)
  local most = 0
  for _, p in ipairs(f.trail) do most = math.max(most, p[9], p[10]) end
  return most
end

test("an aircraft leaves a line from each wing tip, without gaps, that stays and thins out", function()
  for _, level in ipairs {0, 100} do
    local c = jets(level)
    local u = plane()
    c.boats = {u}
    local f = flyBy(c, u, 1, 50, 7, 0)
    assert(#f.trail >= 8 and #f.puff == 0, #f.trail)
    -- a piece's end is another's start, or an end of one of the two lines
    local starts, loose = {}, 0
    for _, p in ipairs(f.trail) do starts[string.format("%.1f %.1f", p[1], p[2])] = true end
    for _, p in ipairs(f.trail) do if not starts[string.format("%.1f %.1f", p[3], p[4])] then loose = loose + 1 end end
    assert(loose <= 2 + 2, loose .. " loose ends")                -- the thirds may differ by a tick's drift
    T.same(f, c.draw(50))
    T.same(f, c.draw(50, {1030, 1020}), -30, -20)
    c.boats = {}
    local gone = c.draw(51)
    local right = 0
    for _, p in ipairs(gone.trail) do right = math.max(right, p[1], p[3]) end
    assert(right < u.x - 1000 + 128 + 1 and #gone.trail >= 8, "nothing beyond the last place seen")
    assert(strongest(c.draw(70)) < strongest(gone))
    assert(#c.draw(400).trail == 0)
  end
end)

test("vapour is white up to 100, and a rainbow only at 101", function()
  for _, level in ipairs {0, 50, 100, 101} do
    local c = jets(level)
    local u = plane()
    c.boats = {u}
    local f, coloured = flyBy(c, u, 1, 50, 7, 0), 0
    for _, p in ipairs(f.trail) do
      local r, g, b = p[11], p[12], p[13]
      if math.max(r, g, b) > 1.1 * math.min(r, g, b) then coloured = coloured + 1 end
    end
    if level > 100 then assert(coloured > #f.trail / 2, "no rainbow") else assert(#f.trail > 0 and coloured == 0, coloured .. " coloured at " .. level) end
  end
end)

test("more vapour in a hard turn than straight on", function()
  local function flown(turn)
    local c = jets(0)
    local u = plane {x = 1500}
    c.boats = {u}
    local way, f = 0, nil
    for t = 1, 40 do
      way = way + turn
      u.x, u.z = u.x + math.cos(way) * 7, u.z + math.sin(way) * 7
      f = c.draw(t)
    end
    return strongest(f), #f.trail
  end
  local a, few = flown(0)
  local b, many = flown(.12)
  assert(b > a * 1.4 and many > few, a .. " " .. b)
end)

test("no trail: on the ground, hovering, unfinished, not flying, or over a gap in what was seen", function()
  for _, t in ipairs {{flying = false}, {building = true}, {type = 2, h = 70, flying = false}} do
    local c = jets(100)
    local u = plane(t)
    c.boats = {u}
    assert(#flyBy(c, u, 1, 40, 7, 0).trail == 0)
  end
  local c = jets(100)
  local u = plane()
  c.boats = {u}
  assert(#flyBy(c, u, 1, 40, .5, 0).trail == 0, "hovering")
  flyBy(c, u, 41, 60, 7, 0)
  c.boats = {}
  c.draw(61)
  u.x = u.x + 300
  local from = u.x
  c.boats = {u}
  local f = flyBy(c, u, 90, 110, 7, 0)
  for _, p in ipairs(f.trail) do
    assert(math.abs(p[3] - p[1]) < 80 and not (p[1] < from - 1000 + 128 - 60 and p[3] > from - 1000 + 128 - 20), "over the gap")
  end
end)

test("one that is badly hurt trails smoke and fire, an unhurt one and one whose health isn't told don't", function()
  local function burns(health)
    local c = jets(0)
    local u = plane {health = health}
    c.boats = {u}
    local f, dark, hot = flyBy(c, u, 1, 50, 7, 0), 0, 0
    for _, p in ipairs(f.trail) do
      if p[11] < .3 then dark = dark + 1 elseif p[11] > 2 then hot = hot + 1 end
    end
    return dark, hot, #f.puff
  end
  local dark, hot, puffs = burns(10)
  assert(dark > 20 and hot > 5 and puffs > 3, dark .. " " .. hot .. " " .. puffs)
  for _, health in ipairs {100, 50, -1} do
    dark, hot, puffs = burns(health)
    assert(dark == 0 and hot == 0 and puffs == 0, health)
  end
end)

test("one that is shot down falls in a burning spiral and blows up where it lands", function()
  for _, level in ipairs {0, 100} do
    local c = jets(level)
    local u = plane {x = 1500}
    c.boats = {u}
    flyBy(c, u, 1, 30, 6, 0)
    c.boats, c.deaths = {}, {u}
    local f = c.draw(31)
    local low, down = 1e9, nil
    for t = 32, 200 do
      f = c.draw(t)
      if #f.light > 0 and not down then
        assert(f.light[1][7] < low or t < 60, "it falls")
        low = f.light[1][7]
        assert(#f.shard >= 3 and #f.trail > 0)
      elseif not down then
        down = t
        assert(low < 90 and #f.puff > 0, low)
      end
    end
    assert(down and down < 130, down)
    assert(#c.draw(700).trail == 0 and #c.frame.puff == 0)
  end
  -- one that was on the ground, or that was never seen flying, doesn't
  local c = jets(50)
  c.deaths = {plane {id = 9}}
  assert(#c.draw(1).light == 0)
end)

test("80 aircraft that turn, burn and die keep to the budget", function()
  local c = jets(100)
  for i = 1, 80 do c.boats[i] = plane {id = i, x = 1100 + i * 18, z = 1200 + i * 7, health = i % 4 == 0 and 10 or 100} end
  local before = 0
  for t = 1, 400 do
    for i, u in ipairs(c.boats) do
      local a = i + t * .05
      u.x, u.z = u.x + math.cos(a) * 7, u.z + math.sin(a) * 7
    end
    if t > 50 and t % 5 == 0 then
      local u = c.boats[t // 5 % 80 + 1]
      c.deaths = {plane {id = u.id, x = u.x // 1, z = u.z // 1}}
      u.id = 1000 + t
    end
    local f = c.draw(t)
    local own = 0
    for _, p in ipairs(f.puff) do if p[6] > 1 or p[6] < .4 then own = own + 1 end end
    assert(#f.trail <= 1200 and #f.light <= 24, #f.trail .. " " .. #f.light .. " " .. own)
    before = math.max(before, #f.trail)
  end
  assert(before > 500, before)
end)

-- A made-up aircraft in the game's 3DO format: a hull with its nose at -z, 40 long and 10 wide, a plate for selecting it, and a wing as a piece of
-- its own to one side. An `open` one has no belly.
local function model(open)
  local function fixed(...) local out = {} for i, v in ipairs {...} do out[i] = string.pack("<i4", math.floor(v * 65536)) end return table.concat(out) end
  local out = {string.rep("\0", 104)}
  local at = 104
  local function put(bytes) out[#out + 1] = bytes at = at + #bytes return at - #bytes end
  local names = {base = put("base\0"), wing = put("wing\0"), metal = put("metal3c\0"), logo = put("32xlogos\0")}
  -- the hull: 8 corners, 6 faces that look out
  local hull = put(fixed(-5, 0, -20, 5, 0, -20, 5, 0, 20, -5, 0, 20, -5, 6, -20, 5, 6, -20, 5, 6, 20, -5, 6, 20))
  local faces = {{0, 1, 2, 3}, {4, 7, 6, 5}, {0, 4, 5, 1}, {1, 5, 6, 2}, {2, 6, 7, 3}, {3, 7, 4, 0}}
  local function prims(list, texture, ground)
    local lists = {}
    for i, f in ipairs(list) do lists[i] = put(string.pack("<I2I2I2I2", f[1], f[2], f[3], f[4])) end
    local first = at
    for i in ipairs(list) do put(string.pack("<i4i4i4i4i4i4i4i4", 0, 4, 0, lists[i], i == ground and 0 or texture, 0, 0, 0)) end
    return first
  end
  local hullPrims = prims({{0, 1, 2, 3}, table.unpack(faces, open and 2 or 1)}, names.metal, 1)
  local wing = put(fixed(0, 0, 0, 20, 0, 0, 20, 0, 10, 0, 0, 10))
  local wingPrims = prims({{0, 3, 2, 1}, {0, 1, 2, 3}}, names.logo)
  local function piece(vertices, count, ground, x, y, z, name, vertexAt, primAt, below)
    return string.pack("<i4i4i4i4", 1, vertices, count, ground) .. fixed(x, y, z) .. string.pack("<i4i4i4i4i4i4", name, 0, vertexAt, primAt, 0, below)
  end
  local bytes = piece(8, open and 6 or 7, 0, 0, 0, 0, names.base, hull, hullPrims, 52) .. piece(4, 2, -1, 5, 3, 0, names.wing, wing, wingPrims, 0)
  return bytes .. table.concat(out):sub(105)
end
local function spinner(level, bytes)
  return T.client({["73_jets"] = nil, ["72_drop"] = true, ["90_lights"] = nil}, function(env, c)
    env.Client.file = function(path)
      if path == "units/thing4.fbi" then return "[UNITINFO] { UnitName=THING4; ObjectName=Plane_X; }" end
      if path == "objects3d/plane_x.3do" then return bytes end
    end
    local d = env.UnitDefs[4]
    env.UnitDefs[4] = setmetatable({unitname = "THING4"}, {__index = d})
  end)
end

test("a model is read with its pieces where they belong, without the plate for selecting it, and shows only its near side", function()
  local c = spinner(0, model())
  local N = c.env.Slopify
  c.draw(1)
  local m = N.model(4)
  assert(m and m.n == 8 and not m.open, "faces: " .. tostring(m and m.n))
  assert(m.wide == 40)
  -- seen from above, nose to the right: the hull is longer than it is wide, and the nose is where the yaw says
  local function box(yaw, pitch, roll)
    c.frame.dots = nil
    assert(N.drawModel(m, 500, 400, yaw, pitch, roll, 0, 0, nil))
    N.sendModels()
    local d = c.frame.dots
    local left, right, top, bottom = 1e9, -1e9, 1e9, -1e9
    for i = 1, #d[1] do left, right, top, bottom = math.min(left, d[1][i]), math.max(right, d[1][i]), math.min(top, d[2][i]), math.max(bottom, d[2][i]) end
    return right - left, bottom - top, #d[1]
  end
  local wide, high, dots = box(0, 0, 0)
  assert(wide >= 35 and wide <= 42 and high < 36, wide .. " x " .. high)
  wide, high = box(math.pi / 2, 0, 0)
  assert(high >= 35 and wide < 34, wide .. " x " .. high)
  wide = box(0, math.pi / 2, 0)
  assert(wide < 14, "nose down it is as wide as it is high")
  local all = 0
  for i = 1, m.n do all = all + #m[i][8] // 3 end
  assert(dots < all * .7, "it shows its far side")
end)

test("how far a model reaches is that of its pieces turned any way about their joints, and one that can't be read has none", function()
  for bytes, wanted in pairs {[model()] = math.sqrt(500), [model():sub(1, 80)] = false, [""] = false} do
    local c = spinner(0, bytes)
    local N = c.env.Slopify
    assert(N.reach(4) == nil, "it is read at once")
    c.draw(1)
    c.panel()
    local far = N.reach(4)
    -- the wing's joint is 5 to the side and 3 up
    if wanted then assert(math.abs(far[1] - 5 - wanted) < .01 and math.abs(far[2] - 3 - wanted) < .01, far[1] .. " " .. far[2]) else assert(far == false) end
  end
end)

test("a model without a belly shows its inside when it is turned over, not a hole", function()
  local c = spinner(0, model(true))
  local N = c.env.Slopify
  c.draw(1)
  local m = N.model(4)
  assert(m and m.n == 7 and m.open)
  assert(N.drawModel(m, 500, 400, 0, 0, math.pi, 0, 0, nil))
  N.sendModels()
  local d, there = c.frame.dots, {}
  for i = 1, #d[1] do there[d[1][i] // 4 * 1000 + d[2][i] // 4] = true end
  for x = 486, 510, 4 do assert(there[x // 4 * 1000 + 100], "a hole at " .. x) end
end)

test("one that is shot down spins as it falls, faster and faster, as its own model", function()
  for level = 0, 100, 50 do
    local c = spinner(level, model())
    c.env.Slopify.setLevel(level)
    local u = plane {x = 1500, h = 260}
    c.boats = {u}
    flyBy(c, u, 1, 30, 6, 0)
    assert(not c.frame.dots, "drawn while btm still draws it")
    c.boats, c.deaths = {}, {u}
    local shapes, before, seen, down = 0, nil, 0, nil
    for t = 31, 200 do
      local f = c.draw(t)
      c.deaths = {}
      local d = f.dots
      if d then
        assert(not down, "it comes back")
        seen = seen + 1
        local key = #d[1] .. " " .. d[1][1] - d[1][#d[1]] .. " " .. d[2][1] - d[2][#d[1]]
        if key ~= before then shapes = shapes + 1 end
        before = key
        assert(#d[1] == #d[2] and #d[1] == #d[3] and #d[1] < 3000)
      elseif seen > 0 then
        down = t
      end
    end
    assert(seen > 25 and down and shapes > seen * .8, seen .. " frames, " .. shapes .. " shapes")
  end
end)

test("one whose model is missing or broken falls as before, in plates", function()
  for _, bytes in ipairs {"", "no model at all, but text that is long enough to be taken for the head of one of them", model():sub(1, 300), string.rep("\255", 4000)} do
    local c = spinner(0, bytes)
    local u = plane {x = 1500, h = 200}
    c.boats = {u}
    flyBy(c, u, 1, 30, 6, 0)
    c.boats, c.deaths = {}, {u}
    local f = c.draw(31)
    f = c.draw(32)
    assert(#f.shard >= 3 and not f.dots)
  end
end)

test("a paused game's falling aircraft stands still", function()
  local c = spinner(0, model())
  local u = plane {x = 1500, h = 260}
  c.boats = {u}
  flyBy(c, u, 1, 30, 6, 0)
  c.boats, c.deaths = {}, {u}
  c.draw(31)
  c.deaths = {}
  c.draw(40)
  local a = c.draw(40).dots
  local b = c.draw(40).dots
  for i = 1, #a[1] do assert(a[1][i] == b[1][i] and a[2][i] == b[2][i] and a[3][i] == b[3][i]) end
end)
