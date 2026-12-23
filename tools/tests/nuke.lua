local T = ...
local test, only, client = T.test, T.only, T.client

local function bang(id, x, size, more)
  local e = {id = id, x = x, z = 1700, h = 72, frame = 0, size = size, splash = false}
  for k, v in pairs(more or {}) do e[k] = v end
  return e
end
-- Runs from a tick to another; look(f, t) sees each frame.
local function run(c, from, to, look)
  local f
  for t = from, to do
    f = c.draw(t)
    if look then look(f, t) end
  end
  return f
end

test("a giant blast makes a mushroom: a cap that rises, wider than its stem, and gone after some 11 to 16 s", function()
  for _, level in ipairs {0, 50, 100, 101} do
    local c = only {"75_nuke"}
    c.env.Slopify.setLevel(level)
    c.draw(9)
    c.explosions = {bang(1, 1900, 250)}
    run(c, 10, 30)
    c.explosions = {}
    local early = run(c, 31, 40)
    local function top(g)
      local y = 1e9
      for _, p in ipairs(g.puff) do if p[3] > 300 then y = math.min(y, p[2]) end end
      return y
    end
    local f = run(c, 41, 150)
    assert(#f.puff > 150 and top(f) < top(early) - 60, #f.puff .. " puffs, top at " .. top(f) .. " after " .. top(early))
    -- how wide it is, at the height of its cap and halfway up
    local highest = 0
    for _, p in ipairs(f.puff) do highest = math.max(highest, p[3]) end
    local function wide(low, high)
      local a, b = 1e9, -1e9
      for _, p in ipairs(f.puff) do
        if p[3] >= low * highest and p[3] < high * highest and p[5] > .4 then a, b = math.min(a, p[1] - p[4]), math.max(b, p[1] + p[4]) end
      end
      return b - a
    end
    local cap, stem = wide(.7, 1.1), wide(.35, .5)
    assert(cap > 2.2 * stem and stem > 20, level .. ": a cap of " .. cap .. " on a stem of " .. stem)
    -- it cools from glowing to grey
    local function hot(g)
      local n = 0
      for _, p in ipairs(g.puff) do if p[6] > 1.2 and p[6] > p[8] * 2 then n = n + 1 end end
      return n / #g.puff
    end
    assert(hot(early) > .1 and hot(run(c, 151, 330)) == 0, "hot " .. hot(early))
    assert(#run(c, 331, 340).puff > 100)
    assert(#run(c, 341, 510).puff == 0)
  end
end)

test("a commander's end has one at once, a tank's none, one in the air none, nor one that comes into sight late", function()
  local c = only {"75_nuke"}
  c.draw(9)
  c.deaths = {T.land {id = 5, type = 2, x = 1900, z = 1700}}
  c.explosions = {bang(1, 1900, 66)}
  assert(#run(c, 10, 20).puff == 0)
  c.deaths = {T.land {id = 6, type = 9, x = 1900, z = 1700}}
  c.explosions = {bang(2, 1900, 40)}
  assert(#c.draw(21).puff > 50)
  c.explosions = {bang(2, 1900, 252, {frame = 4})}      -- the same one, grown: no second cloud
  local before = #c.draw(22).puff
  assert(#c.draw(23).puff <= before + 40)
  for _, more in ipairs {{h = 400}, {frame = 12}} do
    c = only {"75_nuke"}
    c.draw(9)
    c.explosions = {bang(1, 1900, 300, more)}
    assert(#run(c, 10, 30).puff == 0)
  end
end)

test("a nuclear missile's hit is known at once, and flashes before all that it kills; another missile's isn't", function()
  local many = {}
  for _, area in ipairs {512, 128} do
    local c = only({"75_nuke"}, function(env)
      env.WeaponDefs[50] = {kind = 1, damage = 5000, area = area, startSmoke = true, name = "MISSILE"}
    end)
    c.draw(9)
    for t = 10, 12 do
      c.shots = {T.shot {tick = 3, weapon = 50, kind = 1, x = 1850 + t * 4, z = 1700}}
      c.draw(t)
    end
    c.shots, c.explosions = {}, {bang(1, 1900, 45)}         -- still small
    c.draw(13)
    local f = c.draw(14)
    assert((#f.puff > 0) == (area == 512), "area " .. area)
    c.explosions = {bang(1, 1900, 252, {frame = 2})}
    local n = #c.draw(18).puff
    c.explosions = {}
    many[area] = #run(c, 19, 60).puff
    assert(n > 0 and many[area] > 100)
  end
  assert(math.abs(many[512] - many[128]) < 60, "its grown picture makes no second cloud")
  -- one that is lost from sight has none
  local c = only({"75_nuke"}, function(env) env.WeaponDefs[50] = {kind = 1, damage = 5000, area = 512, name = "MISSILE"} end)
  c.draw(9)
  c.shots = {T.shot {tick = 3, weapon = 50, kind = 1, x = 1900, z = 1700}}
  c.draw(10)
  c.shots = {}
  assert(#run(c, 11, 30).puff == 0)
end)

test("the cap stays in the view where it can", function()
  local function top(y)
    local c = only {"75_nuke"}
    c.env.Slopify.setLevel(100)
    c.draw(9)
    c.explosions = {bang(1, 1900, 250, {z = 1000 + y})}
    local f, least = run(c, 10, 160), 1e9
    for _, p in ipairs(f.puff) do least = math.min(least, p[2] - p[4] * .6) end
    return least
  end
  for y = 500, 1000, 100 do assert(top(y) > 0, "a blast at " .. y .. " has its top at " .. top(y)) end
  assert(top(1000) < 1000 - 550, "where there is room it is as high as ever")
end)

test("a paused game's cloud stands still, and scrolls with the map", function()
  local c = client()
  c.draw(9)
  c.explosions = {bang(1, 1900, 300)}
  run(c, 10, 90)
  local a = c.draw(90)
  T.same(a, c.draw(90))
  T.same(a, c.draw(90, {1040, 1030}), -40, -30)
end)

-- The white-out of a frame, 0 to 1.
local function white(f)
  local most = 0
  for _, g in ipairs(f.grade) do if g.flash then most = math.max(most, g.flash[4]) end end
  return most
end

test("the flash swells and fades once; many nukes don't flash more than 3 times in any second", function()
  for _, level in ipairs {0, 100} do
    local c = client()
    c.env.Slopify.setLevel(level)
    c.draw(9)
    c.explosions = {bang(1, 1900, 300)}
    local last, rises, falling, most = 0, 0, true, 0
    run(c, 10, 120, function(f)
      local w = white(f)
      if w > last + 1e-9 and falling then rises, falling = rises + 1, false elseif w < last then falling = true end
      last, most = w, math.max(most, w)
    end)
    assert(rises == 1 and most > .6 and last < .01, rises .. " rises to " .. most)

    -- twelve nukes, a few ticks from each other
    c = client()
    c.env.Slopify.setLevel(level)
    c.draw(9)
    local starts, value, up = {}, 0, false
    run(c, 10, 300, function(f, t)
      if t % 7 == 0 and t < 100 then c.explosions[#c.explosions + 1] = bang(t, 1100 + t * 12, 300) end
      local w = white(f)
      if w > value + .02 and not up then starts[#starts + 1], up = t, true elseif w < value then up = false end
      value = w
    end)
    assert(#starts >= 1)
    for i = 4, #starts do assert(starts[i] - starts[i - 3] >= 30, "four flashes in a second") end
  end
end)

test("over water it is steam, and burns nothing", function()
  local c = client()
  c.draw(9, {0, 1000})
  c.explosions = {bang(1, 300, 300, {h = 60, splash = true})}
  local f
  for t = 10, 60 do f = c.draw(t, {0, 1000}) end
  assert(#f.puff > 100)
  for _, b in ipairs(f.blot) do assert(b[1] ~= "scorch") end
end)

test("five clouds share the puffs", function()
  for _, level in ipairs {0, 100} do
    local c = only {"75_nuke"}
    c.env.Slopify.setLevel(level)
    c.draw(9)
    for i = 1, 5 do c.explosions[i] = bang(i, 1100 + i * 280, 300) end
    local most = 0
    run(c, 10, 330, function(f) most = math.max(most, #f.puff) end)
    assert(most > 150, most)
  end
end)
