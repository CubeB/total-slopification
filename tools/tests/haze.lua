local T = ...
local test, only = T.test, T.only

local function bang(id, x, size) return {id = id, x = x, z = 1500, h = 72, frame = 0, size = size, splash = false} end
local function plants(env)
  local ship = env.UnitDefs[1]
  env.UnitDefs[10] = setmetatable({mobile = false, floater = false, unitname = "ARMFUS"}, {__index = ship})
end

test("what an explosion leaves shimmers for a while, more so after a larger one", function()
  local before = 0
  for _, size in ipairs {50, 250} do
    local c = only {"77_haze"}
    c.draw(9)
    c.explosions = {bang(1, 1500, size)}
    for t = 10, 20 do c.draw(t) end
    c.explosions = {}
    local f = c.draw(21)
    assert(#f.haze == 1 and f.haze[1][5] > .5 and f.haze[1][4] > before)
    before = f.haze[1][4]
    local later = c.draw(60).haze[1]
    assert(not later and size == 50 or later[5] < f.haze[1][5])
    assert(#c.draw(700).haze == 0)
  end
end)

test("barrels, aircraft, hovercraft and power plants are hot; a tank and what is unfinished aren't", function()
  local c = only({"77_haze"}, plants)
  c.draw(9)
  c.shots = {T.shot {tick = 10, weapon = 3}}
  c.draw(10)
  assert(#c.draw(12).haze == 1)
  c.shots = {}
  local t = 200
  for _, case in ipairs {{2, 0}, {3, 1}, {4, 1}, {10, 1}} do
    c.boats, t = {T.land {type = case[1]}}, t + 5
    assert(#c.draw(t).haze == case[2], "type " .. case[1])
    c.boats[1].building = true
    assert(#c.draw(t + 1).haze == 0)
  end
  -- an aircraft's is behind it: heading 0 is to the north, as seen in the game
  c.boats = {T.land {type = 4, heading = 0}}
  local h = c.draw(300).haze[1]
  c.boats = {T.land {type = 4, heading = 32768}}
  local south = c.draw(301).haze[1]
  assert(h[2] > south[2] + 20 and math.abs(h[1] - 528) < 1)
end)

test("lava shimmers where it is, water doesn't, and no more than 256 are asked for", function()
  for _, lava in ipairs {true, false} do
    local c = T.client {lava = lava}
    c.draw(1, {0, 1000})
    for t = 2, 4 do assert((#c.draw(t, {0, 1000}).haze > 0) == lava) end
    for _, h in ipairs(c.frame.haze) do assert(h[1] - 128 < 500 + 64, "over land") end
  end
  -- more than fit: what blasts leave, and power plants too
  local c = only({"77_haze"}, plants)
  c.env.Slopify.setLevel(101)
  c.boats = {}
  for i = 1, 150 do c.boats[i] = T.land {id = i, type = 10, x = 1000 + i * 4, z = 1500} end
  c.draw(1)
  for i = 1, 400 do c.explosions[i] = bang(i, 1000 + i * 4, 60 + i % 200) end
  for t = 2, 12 do c.draw(t) end
  assert(#c.draw(13).haze == 256)
end)

test("the commander's drop has none", function()
  local c = T.client()
  c.boats = {T.land {id = 7, type = 9, x = 1900, z = 1500}}
  for t = 1, 150 do assert(#c.draw(t).haze == 0) end
end)

test("a paused game's haze stands still, and scrolls with the map", function()
  local c = only {"77_haze"}
  c.draw(9)
  c.explosions = {bang(1, 1500, 90)}
  for t = 10, 30 do c.draw(t) end
  local a = c.draw(30)
  assert(#a.haze == 1)
  T.same(a, c.draw(30))
  T.same(a, c.draw(30, {1040, 1030}), -40, -30)
end)
