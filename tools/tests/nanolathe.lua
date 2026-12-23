local T = ...
local test, only = T.test, T.only

-- Type 10 is a building, 11 one that builds, 12 a factory. A unit's orders are in c.orders[id].
local function yard(env, c)
  local ship = env.UnitDefs[1]
  local function as(t) return setmetatable(t, {__index = ship}) end
  env.UnitDefs[10] = as {mobile = false, floater = false}
  env.UnitDefs[11] = as {floater = false, builder = true, buildRange = 80}
  env.UnitDefs[12] = as {mobile = false, floater = false, builder = true, buildRange = 80}
  c.orders = {}
  env.View.orders = function(id, names)
    local o = c.orders[id]
    local out = {n = o and 1 or 0}
    for _, name in ipairs(names) do out[name] = {o and (o[name] or 0)} end
    return out
  end
end
local function site(t)
  t.type, t.building, t.moving = t.type or 10, true, false
  return T.land(t)
end

test("what is being built is a hologram in its owner's colour, whoever's it is", function()
  local before = 0
  for _, level in ipairs {0, 100} do
    local c = only({"79_nanolathe"}, yard)
    c.env.Slopify.setLevel(level)
    c.boats = {site {id = 1, x = 1500, owner = 0, built = 1}, site {id = 2, x = 1700, owner = 1, built = 1}, T.land {id = 3, type = 2, x = 1600}}
    local f
    for t = 1, 40 do
      c.boats[1].built, c.boats[2].built = t * 5, t * 5
      f = c.draw(t)
    end
    assert(#f.build == 2 and f.build[1][1] == 1 and f.build[1][2] > before)
    assert(f.build[1][5] > f.build[1][3] and f.build[2][3] > f.build[2][5], "blue and red")
    assert(#f.trail >= 4 and #f.shard > 2 and #f.light >= 2)
    before = f.build[1][2]
    -- nobody works on it: it dims, with no beams or sparks
    for t = 41, 130 do f = c.draw(t) end
    assert(#f.build == 2 and #f.trail == 0 and #f.shard == 0 and #f.light == 0)
  end
end)

test("beams go from the player's own builders alone, and only to what they build", function()
  local c = only({"79_nanolathe"}, yard)
  c.env.Slopify.setLevel(0)
  local function beams(builder, order)
    c.boats, c.orders = {site {id = 1, x = 1500, z = 1500, built = c.now}, builder}, {[9] = order}
    local drawn
    for t = c.now + 1, c.now + 12 do
      c.boats[1].built = t
      drawn = #c.draw(t).trail
    end
    return drawn - 2           -- the two of the scanning beam
  end
  assert(beams(nil) == 0)
  assert(beams(T.land {id = 9, type = 11, x = 1580, own = true, moving = false}, {target = 1}) > 0)
  assert(beams(T.land {id = 9, type = 11, x = 1580, own = true, moving = false}, {target = 77, x = 1900, z = 1900}) == 0, "it builds another")
  assert(beams(T.land {id = 9, type = 11, x = 1580, own = true, moving = false}) == 0, "it does nothing")
  assert(beams(T.land {id = 9, type = 11, x = 1580, own = true, moving = false}, {target = -1, x = 1500, z = 1500}) == 0,
    "it waits for the place to clear")
  assert(beams(T.land {id = 9, type = 11, x = 1580}, {target = 1}) == 0, "an enemy's")
  assert(beams(T.land {id = 9, type = 2, x = 1580, own = true, moving = false}, {target = 1}) == 0, "a tank")
  assert(beams(T.land {id = 9, type = 12, x = 1510, own = true, moving = false}) > 0, "a factory")
end)

test("a finished one flashes once, with a ring; one that is gone or comes into sight finished doesn't", function()
  local c = only({"79_nanolathe"}, yard)
  c.boats = {site {id = 1, x = 1500, built = 900}, site {id = 2, x = 1700, built = 900}}
  for t = 1, 10 do c.draw(t) end
  c.boats = {T.land {id = 1, type = 10, x = 1500}, T.land {id = 5, type = 10, x = 1900}}
  local f = c.draw(11)
  assert(#f.build == 0 and #f.light == 1 and f.light[1][3] <= 170, #f.light)
  local rings, shards = 0, 0
  for t = 12, 60 do
    f = c.draw(t)
    rings, shards = rings + #f.ring, math.max(shards, #f.shard)
    assert(#f.ring <= 1)
  end
  assert(rings > 5 and shards > 5 and #f.light == 0 and #f.ring == 0)
end)

test("200 works and 30 builders keep to the limits", function()
  local c = only({"79_nanolathe"}, yard)
  c.env.Slopify.setLevel(101)
  for t = 1, 200 do
    c.boats = {}
    for i = 1, 200 do c.boats[i] = site {id = t // 20 * 200 + i, x = 1000 + i % 20 * 85, z = 1100 + i // 20 * 80, built = t} end
    for i = 201, 230 do
      c.boats[i] = T.land {id = 60000 + i, type = 11, own = true, x = 1000 + i % 20 * 85, z = 1140}
      c.orders[60000 + i] = {target = t // 20 * 200 + i % 20 + 20}
    end
    local f = c.draw(t)
    assert(#f.build == 128 and #f.trail <= 200)
  end
end)
