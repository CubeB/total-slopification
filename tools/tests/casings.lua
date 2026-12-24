-- Shell casings (lua/71_casings.lua). Of the fake weapons 3 is a tank's gun, 4 a machine gun and 5 the blast of a dying unit.
local T = ...
local test, shot = T.test, T.shot

local function casings(level)
  local c = T.only({"71_casings"})
  c.env.Slopify.setLevel(level or 0)
  c.draw(9)
  return c
end
local function run(c, from, to, at)
  local f
  for t = from, to do f = c.draw(t, at) end
  return f
end

test("a gun throws out brass sideways, which bounces, lies there and is gone in the end", function()
  for _, level in ipairs {0, 100} do
    local c = casings(level)
    c.shots = {shot {tick = 10, weapon = 3, x = 1512}}             -- it flies to the east
    local f = c.draw(10)
    local n = #f.shard
    assert(n >= 1 and n <= 5, n)
    c.shots = {}
    local top = 0
    for t = 11, 100 do
      f = c.draw(t)
      assert(#f.shard == n)
      for _, s in ipairs(f.shard) do
        top = math.max(top, s[3])
        assert(s[3] >= 70, "under the ground")
        assert(s[8] > s[9] and s[9] > s[10] * 2, "golden")
      end
    end
    assert(top > 83, top)
    for _, s in ipairs(f.shard) do
      local x, z = s[1] - 628, s[2] + s[3] / 2 - 532
      assert(z > 6 and z > math.abs(x + 8) * .8, "to the gun's right: " .. x .. " " .. z)
    end
    local still = c.draw(101)
    for i, s in ipairs(still.shard) do assert(s[1] == f.shard[i][1] and s[2] == f.shard[i][2] and s[5] == f.shard[i][5], "at rest") end
    T.same(still, c.draw(101))
    T.same(still, c.draw(101, {1100, 1040}), -100, -40)
    -- a few seconds more, a second of them to fade, and longer at a high level
    local least, most = level == 0 and 60 or 105, level == 0 and 200 or 290
    assert(#c.draw(least).shard == n and #run(c, least + 1, most).shard == 0)
  end
end)

test("a shot that doesn't show its way at once is waited for", function()
  local c = casings()
  c.shots = {shot {tick = 10, weapon = 3}}
  assert(#c.draw(10).shard == 0)
  c.shots[1].z = 1530
  local f = c.draw(11)
  assert(#f.shard == 1)
  c.shots = {}
  f = run(c, 12, 70)
  assert(f.shard[1][1] < 628 - 5, "to the south, so its right is the west")
  c.shots = {shot {tick = 71, weapon = 3}}
  assert(#run(c, 71, 75).shard == 2, "one that never shows it throws one all the same")
end)

test("a big gun has big casings; lasers, missiles, flames, bombs, lightning and a unit's blast have none", function()
  local c = casings()
  c.shots = {shot {tick = 10, weapon = 4, x = 1512}}
  local small = c.draw(10).shard[1][4]
  c.shots = {shot {tick = 11, weapon = 3, x = 1512}}
  local f = c.draw(11)
  assert(f.shard[2][4] > small * 1.6)
  c = casings()
  c.shots = {}
  for kind = 0, 7 do if kind ~= 4 then c.shots[#c.shots + 1] = shot {tick = 10, weapon = 3, kind = kind, x = 1512} end end
  c.shots[#c.shots + 1] = shot {tick = 10, weapon = 5, x = 1512}
  c.shots[#c.shots + 1] = shot {tick = 10, weapon = 3, x = 1512, startSeen = false}
  for t = 10, 14 do assert(#c.draw(t).shard == 0) end
end)

test("over water they fall in with a little splash", function()
  local c = casings()
  c.draw(9, {0, 1000})
  c.shots = {shot {tick = 10, weapon = 3, x = 312, sx = 300}}
  assert(#c.draw(10, {0, 1000}).shard == 1)
  c.shots = {}
  local splashed = false
  for t = 11, 60 do
    local f = c.draw(t, {0, 1000})
    if #f.shard == 0 and #f.puff > 0 then splashed = true end
  end
  assert(splashed and #c.draw(200, {0, 1000}).shard == 0)
end)

test("in a long battle there are never too many, none goes at once, and all go in the end", function()
  local c = casings(100)
  local most, was = 0, {}
  for t = 10, 700 do
    c.shots = {}
    for i = 1, 12 do c.shots[i] = shot {tick = t, weapon = 4, x = 1512 + i * 3, sx = 1500 + i * 3} end
    local f = c.draw(t)
    most = math.max(most, #f.shard)
    local sizes = {}
    for _, s in ipairs(f.shard) do sizes[#sizes + 1] = s[4] end
    -- a plate shrinks as it goes: so many small ones as go in the next ticks
    if t > 400 and #was > 0 then assert(math.abs(#sizes - #was) < 40, "all at once") end
    was = sizes
  end
  assert(most <= 400 and most > 250, most)
  c.shots = {}
  assert(#run(c, 701, 1000).shard == 0)
end)

test("they are cartridge cases where btm has them, which spin, lie and fade", function()
  local c = casings(100)
  local all
  c.env.Fx.cases = function(...)
    local a = {...}
    all = {}
    for i = 1, a[11] do
      all[i] = {}
      for k = 1, 10 do all[i][k] = type(a[k]) == "table" and a[k][i] or a[k] end
    end
  end
  c.shots = {shot {tick = 10, weapon = 3, x = 1512}, shot {tick = 10, weapon = 4, x = 1512}}
  local thick, turns, faded, last = {}, {}, 0, nil
  for t = 10, 300 do
    all = {}
    assert(#c.draw(t).shard == 0, "and no plates")
    c.shots = {}
    for _, s in ipairs(all) do
      local x, y, h, long, angle, r, g, b, part, alpha = table.unpack(s)
      assert(x and y and h >= 70 and angle and part >= .27 and part <= .4 and r > g and g > b * 2)
      local wide = long * part
      assert(wide > 1.9 and wide < 3.9, "as wide as a barrel: " .. wide)
      assert(alpha > 0 and alpha <= 1 and (t > 100 or alpha == 1), alpha)
      if alpha < 1 then faded = faded + 1 end
      thick[long] = part
    end
    if all[1] then turns[t], last = all[1][5], t end
  end
  assert(turns[12] ~= turns[11] and turns[13] ~= turns[12] and turns[last] == turns[last - 1], "they spin until they lie")
  assert(last > 105 and last < 290 and faded >= 25, "the last at " .. last)
  local long, short = 0, 99
  for v in pairs(thick) do long, short = math.max(long, v), math.min(short, v) end
  assert(long > short * 1.2 and thick[long] < thick[short], "a large gun's is the longer one")
end)

test("a paused game throws none", function()
  local c = casings()
  c.shots = {shot {tick = 10, weapon = 3, x = 1512}}
  local f = c.draw(10)
  for _ = 1, 5 do T.same(f, c.draw(10)) end
end)
