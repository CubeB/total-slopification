-- Tests of 74_hitmarkers.lua, run by tools/test.lua with its kit.
local kit = ...
local test, only = kit.test, kit.only

-- A strict stand-in for what draws and sounds: what was drawn is in c.marks and c.words, what was played in c.sounds.
local function setup(env, c)
  c.marks, c.words, c.sounds, c.images, c.most = {}, {}, {}, 0, 0
  env.Image.pixels = function(w, h, bytes, clear)
    assert(math.type(w) == "integer" and #bytes == w * h and clear)
    c.images = c.images + 1
    c.most = math.max(c.most, c.images)
    local solid = 0
    for i = 1, #bytes, 7 do if bytes:byte(i) ~= clear then solid = solid + 1 end end
    assert(solid > 0, "an empty picture")
    return {w = w, h = h}
  end
  env.Image.free = function(image) assert(not image.freed) image.freed, c.images = true, c.images - 1 end
  env.Draw.image = function(image, x, y)
    assert(not image.freed and math.type(x) == "integer" and math.type(y) == "integer")
    c.marks[#c.marks + 1] = {x = x + image.w // 2, y = y + image.h // 2, size = image.w}
  end
  env.Draw.text = function(x, y, text, colour, font)
    assert(math.type(x) == "integer" and math.type(y) == "integer" and type(text) == "string" and colour >= 0 and (font == "small" or font == "normal"))
    c.words[#c.words + 1] = text
  end
  env.Client.sound = function(path, volume, x, z)
    assert(path:find("^sounds/slop_%a+%d%.wav$") and volume > 0 and volume <= 1 and x and z)
    c.sounds[#c.sounds + 1] = {path = path, volume = volume}
    return true
  end
end

local function hit(x, z, more)
  local h = {x = x, z = z, h = 70, target = 5, type = 2, weapon = 3, damage = 40, kill = false}
  for k, v in pairs(more or {}) do h[k] = v end
  return h
end

local function start(level)
  local c = only({"74_hitmarkers"}, setup)
  c.env.Slopify.setLevel(level)
  for t = 1, 60 do c.draw(t) end
  assert(#c.marks == 0 and #c.sounds == 0)
  function c.at(t, ...)
    c.marks, c.words = {}, {}
    return c.draw(t, ...)
  end
  return c
end

test("a hit snaps a mark on at its place, large at first, and it is gone in a third of a second", function()
  local c = start(0)
  c.hits = {hit(1500, 1400)}
  c.at(61)
  assert(#c.marks == 1 and #c.sounds == 1 and c.sounds[1].path:find("slop_hit"))
  assert(math.abs(c.marks[1].x - (128 + 500)) <= 1 and math.abs(c.marks[1].y - (32 + 400 - 35)) <= 1)
  local first = c.marks[1].size
  c.at(63)
  assert(c.marks[1].size < first)
  c.at(66, {1010, 1000})
  assert(math.abs(c.marks[1].x - (128 + 490)) <= 1, "it stays on the map")
  c.at(71)
  assert(#c.marks == 0 and #c.words == 0)
end)

test("a kill's mark is larger, stays longer and sounds fuller; also when only the death was seen", function()
  for _, way in ipairs {"hit", "death"} do
    local c = start(0)
    if way == "hit" then
      c.hits = {hit(1500, 1400, {kill = true})}
    else
      c.deaths = {{id = 5, type = 2, owner = 1, x = 1500, h = 70, z = 1400, byMe = true}}
    end
    c.at(61)
    assert(#c.marks == 1 and c.sounds[1].path:find("slop_kill"))
    c.at(65)
    local large = c.marks[1].size
    -- the death of the same unit, told later, makes no second one
    if way == "hit" then c.deaths = {{id = 5, type = 2, owner = 1, x = 1530, h = 70, z = 1400, byMe = true}} end
    c.at(72)
    assert(#c.marks == 1 and #c.sounds == 1)
    c = start(0)
    c.hits = {hit(1500, 1400)}
    c.at(61)
    c.at(65)
    assert(c.marks[1].size < large)
  end
  local c = start(0)
  c.deaths = {{id = 5, type = 2, owner = 1, x = 1500, h = 70, z = 1400, byMe = false}}
  c.at(61)
  assert(#c.marks == 0 and #c.sounds == 0, "not the player's own")
end)

test("hits at one place share a mark; out of the view there are none, and no sound", function()
  local c = start(0)
  for i = 1, 40 do c.hits[i] = hit(1500 + i % 5, 1400 + i % 7) end
  c.at(61)
  assert(#c.marks == 1, #c.marks)
  c = start(0)
  c.hits = {hit(9000, 1400)}
  c.at(61)
  assert(#c.marks == 0 and #c.sounds == 0)
end)

test("numbers float up from the middle of the slider on, and never at level 0", function()
  for _, level in ipairs {0, 100} do
    local c, words = start(level), 0
    for t = 61, 160 do
      if t % 10 == 0 then c.hits = {hit(1100 + t * 5, 1400)} end
      c.at(t)
      words = words + #c.words
    end
    assert(level == 0 and words == 0 or level == 100 and words > 100, words)
  end
end)

test("a storm of hits: few marks at 0, many at 100, seldom a sound, and it stays cheap", function()
  local before = 0
  for _, level in ipairs {0, 50, 100, 101} do
    local c, most, soft = start(level), 0, 0
    for t = 61, 660 do
      for i = 1, 300 do c.hits[i] = hit(math.random(1000, 2700), math.random(1000, 1900), {target = i, kill = i % 50 == 0, damage = i % 90}) end
      c.at(t)
      most = math.max(most, #c.marks)
    end
    assert(most > before or level == 101, most)
    assert(most <= (level == 0 and 14 or 100), most)
    before = most
    assert(#c.sounds > 40 and #c.sounds < 600 / 3.9, #c.sounds .. " sounds in 20 seconds")
    assert(c.sounds[#c.sounds].volume < .35, "a long battle is softer")
    assert(c.most <= 50)
  end
end)

-- What it makes of a fight there is in stock.lua.
test("without View.hits the script still runs, and marks nothing while nothing is hit", function()
  local c = kit.client({old = true}, setup)
  assert(not c.env.View.hits)
  for t = 1, 60 do c.draw(t) end
  assert(c.env.Slopify.works("hitmarkers") and #c.marks == 0 and #c.words == 0)
end)
