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
