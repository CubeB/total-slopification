local T = ...
local test, only = T.test, T.only
local function bang(id, x, size) return {id = id, x = x, z = 1500, h = 72, frame = 0, size = size, splash = false} end

test("a wind blows in every frame, changes slowly, and stands still in a pause", function()
  local mean = {}
  for _, level in ipairs {0, 100} do
    local c = only {"78_nature"}
    c.env.Slopify.setLevel(level)
    local last, sum, low, high = nil, 0, 9, 0
    for t = 400, 1900 do
      local w = c.draw(t).wind
      assert(w[1] <= 4)
      if last then assert(math.abs(w[1] - last[1]) < .08 and math.abs(w[2] - last[2]) < .05, "a jump") end
      if t > 800 then assert(w[1] > .1) low, high = math.min(low, w[1]), math.max(high, w[1]) end
      last, sum = w, sum + w[1]
    end
    assert(high > low * 1.3)
    mean[level] = sum
    local w = c.draw(1900).wind
    assert(w[1] == last[1] and w[2] == last[2])
  end
  assert(mean[100] > 2 * mean[0])
end)

test("gusts pass over the view, one at a time", function()
  local c = only {"78_nature"}
  local passed, on = 0, false
  for t = 1, 2500 do
    local f = c.draw(t)
    assert(#f.gust <= 1)
    if #f.gust == 1 and not on then passed = passed + 1 end
    on = #f.gust == 1
  end
  assert(passed >= 3, passed)
end)

test("nothing moves at the commander's drop, and the wind rises slowly after it", function()
  local c = T.client()
  c.boats = {T.land {id = 7, type = 9, x = 1900, z = 1500}}
  for i = 1, 40 do c.features[i] = {type = 1, cx = 110 + i % 10, cz = 90 + i // 10, x = 1768 + i % 10 * 16, z = 1448 + i // 10 * 16, h = 70} end
  local hit, last = nil, 0
  for t = 1, 1200 do
    local f = c.draw(t)
    if f.crater then hit = hit or t end
    if c.env.Slopify.dropping then
      assert(not f.wind and #f.gust == 0, "at " .. t)
    elseif f.wind then
      assert(hit and f.wind[1] - last < .05, "the wind jumps")
      last = f.wind[1]
    end
  end
  assert(hit and last > .1)
end)

test("explosions and big guns push the plants away, and too many share what there is", function()
  local c = only {"78_nature"}
  c.draw(9)
  c.explosions = {bang(1, 1500, 200)}
  local a = c.draw(11).gust[1]
  local b = c.draw(16).gust[1]
  assert(a and b[3] > a[3] and b[5] < a[5])
  c.explosions = {}
  c.shots = {T.shot {tick = 60, weapon = 3}}
  c.draw(60)
  assert(#c.draw(62).gust >= 1)
  c.shots = {}
  for i = 1, 400 do c.explosions[i] = bang(10 + i, 1000 + i * 4, 40 + i % 200) end
  for t = 63, 80 do assert(#c.draw(t).gust <= 64) end
  assert(#c.draw(66).gust > 20)
end)

test("the more slop, the more leaves are torn off; none without trees, and none at 0", function()
  for _, level in ipairs {0, 50, 100} do
    for _, wood in ipairs {true, false} do
      local c = only {"78_nature"}
      c.env.Slopify.setLevel(level)
      for i = 1, wood and 50 or 0 do c.features[i] = {type = 1, cx = 90 + i % 10, cz = 90 + i // 10, x = 1440 + i % 10 * 16, z = 1440 + i // 10 * 16, h = 70} end
      c.draw(9)
      c.explosions = {bang(1, 1500, 200)}
      local most = 0
      for t = 10, 40 do most = math.max(most, #c.draw(t).shard) end
      assert((most > 5) == (wood and level > 0), level .. ": " .. most)
    end
  end
end)
