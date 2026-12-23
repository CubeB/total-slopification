-- Scorched battlefields (lua/69_scorch.lua).
local T = ...
local test, land = T.test, T.land

local function scorch(level)
  local c = T.only({"69_scorch"})
  c.env.Slopify.setLevel(level or 50)
  c.draw(1)
  return c
end
local function bang(id, x, size, more)
  local e = {id = id, x = x, z = 1500, h = 72, frame = 0, size = size, splash = false}
  for k, v in pairs(more or {}) do e[k] = v end
  return e
end
local function of(f, kind)
  local all = {}
  for _, m in ipairs(f.mark) do if m[1] == kind then all[#all + 1] = m end end
  return all
end
local function run(c, from, to)
  local f
  for t = from, to do f = c.draw(t) end
  return f
end
-- One explosion, from its start to when its mark is all there.
local function explode(c, e)
  local t = c.now
  c.explosions = {e}
  run(c, t + 1, t + 8)
  c.explosions = {}
  return run(c, t + 9, t + 40)
end

test("an explosion on land burns the ground by its size, and the mark stays where it was", function()
  for _, level in ipairs {0, 100} do
    local c = scorch(level)
    explode(c, bang(1, 1300, 36))
    local f = explode(c, bang(2, 1700, 200))
    local marks = of(f, "scorch")
    assert(#marks == 2, #marks)
    table.sort(marks, function(a, b) return a[2] < b[2] end)
    assert(marks[2][6] > marks[1][6] * 1.8, "the larger by its size")
    assert(marks[1][2] == 1300 - 1000 + 128 and marks[1][3] == 1500 - 36 - 1000 + 32, "in its place")
    T.same(f, c.draw(c.now, {1100, 1040}), -100, -40)
    -- the small one heals, the large one is there for the match
    marks = of(run(c, c.now + 1, c.now + 1), "scorch")
    for t = c.now + 1, c.now + 40000, 7 do f = c.draw(t) end
    assert(#of(f, "scorch") == 1 and of(f, "scorch")[1][6] > 60 and of(f, "scorch")[1][8] > .5)
  end
end)

test("no burns from splashes, on water, in the air, while the drop is on, or from the mod's own explosions", function()
  local c = scorch()
  c.env.Slopify.dropping = true
  assert(#explode(c, bang(9, 1500, 200)).mark == 0)
  c.env.Slopify.dropping = nil
  c.env.Slopify.addBlast(1500, 1500, 70, 300, false)
  assert(#run(c, c.now + 1, c.now + 30).mark == 0)
  assert(#explode(c, bang(1, 1500, 200, {splash = true})).mark == 0)
  assert(#explode(c, bang(2, 1500, 200, {h = 200})).mark == 0)
  c.explosions = {bang(3, 300, 200, {h = 60})}                   -- west of 500 the ground is under water
  for t = c.now + 1, c.now + 20 do assert(#c.draw(t, {0, 1000}).mark == 0) end
  c.env.Slopify.scorch(300, 1500, 200)
  assert(#c.draw(c.now + 20, {0, 1000}).mark == 0)
end)

test("hits on one place make one mark that grows, but not for ever", function()
  local c = scorch()
  local first = of(explode(c, bang(1, 1500, 100)), "scorch")[1][6]
  local f
  for i = 2, 200 do
    c.explosions = {bang(i, 1500 + i % 9, 60)}
    f = run(c, c.now + 1, c.now + 8)
  end
  f = run(c, c.now + 1, c.now + 60)
  local marks = of(f, "scorch")
  assert(#marks == 1 and marks[1][6] > first and marks[1][6] <= first * 1.51, #marks .. " " .. marks[1][6])
  -- a much larger one takes it in
  f = explode(c, bang(300, 1510, 400))
  f = run(c, c.now + 1, c.now + 150)
  assert(#of(f, "scorch") == 1 and of(f, "scorch")[1][6] > 150)
end)

test("the marks keep to their number, and the smallest go first", function()
  local c = scorch(100)
  local id, large = 0, 0
  for round = 1, 60 do
    c.explosions = {}
    for k = 1, 20 do
      id = id + 1
      c.explosions[k] = bang(id, 1050 + math.random(0, 1700), id % 40 == 0 and 260 or 30, {z = 1050 + math.random(0, 850)})
      if id % 40 == 0 then large = large + 1 end
    end
    run(c, c.now + 1, c.now + 9)
  end
  local marks = of(run(c, c.now + 1, c.now + 200), "scorch")
  assert(#marks > 100 and #marks <= 450, #marks)
  local found = 0
  for _, m in ipairs(marks) do if m[6] > 100 then found = found + 1 end end
  assert(found >= large * .4, found .. " of " .. large .. " large ones")        -- some lie on each other
end)

test("a unit that dies on land leaves oil and a fire that dies down; one in the air or on water doesn't", function()
  for _, level in ipairs {0, 100} do
    local c = scorch(level)
    c.deaths = {land {id = 5, type = 2, x = 1500}}
    local early = run(c, 2, 60)
    assert(#of(early, "oil") == 1 and #early.light == 1 and #early.puff >= 8, #early.puff)
    local hot, dark = 0, 0
    for _, p in ipairs(early.puff) do
      if p[6] > 1 then hot = hot + 1 elseif p[6] < .5 then dark = dark + 1 end
    end
    assert(hot >= 2 and dark >= 1)
    T.same(early, c.draw(60))
    T.same(early, c.draw(60, {1100, 1040}), -100, -40)
    assert(c.draw(61).light[1][4] ~= c.draw(62).light[1][4], "it flickers")
    local late = run(c, 63, 2600)
    assert(#late.puff == 0 and #late.light == 0 and #of(late, "oil") == 1)
  end
  local c = scorch()
  c.deaths = {land {id = 5, type = 4, x = 1500, h = 180}, land {id = 6, type = 1, x = 300, h = 60}}
  assert(#run(c, 2, 30).mark == 0)
  assert(#c.draw(31, {0, 1000}).mark == 0 and #c.frame.puff == 0)
end)

test("many fires share their puffs", function()
  local c = scorch(100)
  for i = 1, 60 do c.deaths[i] = land {id = i, type = 2, x = 1050 + i * 25, z = 1100 + i * 10} end
  for t = 2, 200 do
    local f = c.draw(t)
    assert(#f.puff <= 160 and #f.light <= 40, #f.puff .. " " .. #f.light)
    if t == 60 then assert(#f.puff > 100, #f.puff) end
  end
end)

test("the nuke's call, and the effect switched off", function()
  local c = scorch()
  c.env.Slopify.scorch(1500, 1500, 900)
  local f = run(c, 2, 40)
  assert(#f.mark == 1 and f.mark[1][6] == 250)
  c.env.Slopify.off.scorch = true
  c.env.Slopify.scorch(1900, 1500, 90)
  assert(#c.draw(41).mark == 0)
  c.env.Slopify.off.scorch = nil
  assert(#run(c, 42, 80).mark == 1)
end)
