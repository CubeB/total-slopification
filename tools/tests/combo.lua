-- Tests of 76_combo.lua, run by tools/test.lua with its kit.
local kit = ...
local test, only = kit.test, kit.only

local function bytes(path)
  local f = io.open("data/" .. path, "rb")
  if not f then return nil end
  local text = f:read("a")
  f:close()
  return text
end

-- c.drawn holds each picture drawn, with the clip it was drawn in; c.fills the rectangles; c.sounds what was played.
local function setup(env, c)
  c.drawn, c.fills, c.sounds, c.pixels, c.most = {}, {}, {}, 0, 0
  local clip
  env.Client.file = bytes
  env.Image.pixels = function(w, h, text, clear)
    assert(math.type(w) == "integer" and math.type(h) == "integer" and #text == w * h, "a picture of another size")
    assert(clear == 1)
    c.pixels = c.pixels + w * h
    c.most = math.max(c.most, c.pixels)
    return {w = w, h = h}
  end
  env.Image.free = function(image) assert(not image.freed) image.freed, c.pixels = true, c.pixels - image.w * image.h end
  env.Draw.clip = function(x0, y0, x1, y1)
    clip = x0 and {x0, y0, x1, y1}
    if x0 then
      assert(math.type(x0) == "integer" and math.type(y0) == "integer" and math.type(x1) == "integer" and math.type(y1) == "integer")
      assert(x0 >= 128 and y0 >= 32 and x1 <= c.width and y1 <= c.height - 32 and x1 > x0 and y1 > y0, "outside the battle view")
    end
  end
  env.Draw.image = function(image, x, y)
    assert(not image.freed and math.type(x) == "integer" and math.type(y) == "integer")
    c.drawn[#c.drawn + 1] = {image = image, x = x, y = y, clip = clip}
  end
  local fill = env.Draw.fill
  env.Draw.fill = function(x0, y0, x1, y1, colour)
    if c.screen then return fill(x0, y0, x1, y1, colour) end
    assert(math.type(x0) == "integer" and math.type(y0) == "integer" and x1 > x0 and y1 > y0 and colour >= 0)
    c.fills[#c.fills + 1] = {x0, y0, x1, y1}
  end
  env.Client.sound = function(path, volume)
    assert(bytes(path), path .. " isn't there")
    assert(volume > 0 and volume <= 1)
    c.sounds[#c.sounds + 1] = path
    return true
  end
  c.clipped = function() return clip end
end

local id = 0
local function kills(n, byMe)
  local list = {}
  for i = 1, n do
    id = id + 1
    list[i] = {id = id, type = 2, owner = 1, x = 1500, h = 70, z = 1500, byMe = byMe ~= false}
  end
  return list
end

local function start(level, width, height)
  local c = only({"76_combo"}, setup)
  c.width, c.height = width or 1280, height or 960
  c.env.Slopify.setLevel(level)
  function c.at(t)
    c.drawn, c.fills = {}, {}
    local f = c.draw(t)
    assert(not c.clipped(), "the clip is left set")
    return f
  end
  for t = -80, 30 do c.at(t) end                       -- the colours are matched meanwhile
  assert(#c.drawn == 0 and #c.fills == 0)
  return c
end

test("two quick kills slam a word on; it goes, and the count with its bar until the time is over", function()
  local c = start(0)
  c.deaths = kills(1)
  c.at(31)
  assert(#c.sounds == 0 and #c.drawn == 0, "one kill is no combo")
  c.deaths = kills(1)
  c.at(50)
  c.at(51)
  assert(#c.sounds == 1 and c.sounds[1] == "sounds/slop_combo1.wav", c.sounds[1])
  local sizes = {}
  for t = 52, 60 do
    c.at(t)
    for _, d in ipairs(c.drawn) do if not d.clip then sizes[#sizes + 1] = d.image.w end end
    assert(#c.fills >= 2)
  end
  assert(sizes[1] > 448 and sizes[#sizes] == 448, "it comes down from large")
  local bar = c.fills[2][3] - c.fills[2][1]
  c.at(120)
  for _, d in ipairs(c.drawn) do assert(d.image.w == 440, "only digits") end
  assert(#c.drawn == 2 and c.fills[2][3] - c.fills[2][1] < bar)
  c.at(50 + 107)
  assert(#c.drawn == 0 and #c.fills == 0)
  -- and it starts from the first word again
  c.deaths = kills(2)
  for t = 160, 170 do c.at(t) end
  assert(#c.sounds == 2 and c.sounds[2] == c.sounds[1])
end)

test("only the player's own kills count", function()
  local c = start(100)
  c.deaths = kills(20, false)
  for t = 31, 60 do c.at(t) end
  assert(#c.drawn == 0 and #c.sounds == 0)
end)

test("each word comes in turn, and the last again and again; many at once go straight to theirs", function()
  local c = start(0)
  local at = 31
  for n = 1, 50 do
    c.deaths = kills(1)
    for _ = 1, 20 do c.at(at) at = at + 1 end
  end
  assert(#c.sounds == 9, #c.sounds)              -- seven words, and the last again at 38 and at 50
  for i = 1, 9 do assert(c.sounds[i] == "sounds/slop_combo" .. math.min(i, 7) .. ".wav") end
  c = start(0)
  c.deaths = kills(30)
  for t = 31, 45 do c.at(t) end
  assert(#c.sounds == 1 and c.sounds[1] == "sounds/slop_combo7.wav")
end)

test("a word shakes the view and flares, but not with the shake off or the panel open", function()
  local c = start(50)
  c.deaths = kills(3)
  local shook
  for t = 31, 60 do shook = c.at(t).shake or shook end
  assert(shook)
  for _, way in ipairs {"off", "still"} do
    c = start(50)
    if way == "off" then c.env.Slopify.off.shake = true else c.env.Slopify.still = true end
    c.deaths = kills(3)
    for t = 31, 60 do assert(not c.at(t).shake) end
  end
end)

test("at every level and size of the view it keeps to the view, the limits and few pixels", function()
  for _, size in ipairs {{640, 480}, {1280, 960}, {1920, 1080}, {3840, 2160}} do
    for _, level in ipairs {0, 50, 100, 101} do
      local c = start(level, size[1], size[2])
      for t = 31, 330 do
        if t % 6 == 0 then c.deaths = kills(1 + t % 2) end
        c.at(t)
        for _, f in ipairs(c.fills) do assert(f[1] >= 128 and f[2] >= 32 and f[3] <= size[1] and f[4] <= size[2] - 32, "a fill outside the view") end
      end
      assert(#c.sounds >= 7 and c.most < 6e6, #c.sounds .. " " .. c.most)
    end
  end
end)

test("the level may change in the middle, a paused match stands still, and one loaded again starts afresh", function()
  local c = start(0)
  c.deaths = kills(4)
  for t = 31, 40 do c.at(t) end
  c.at(40)
  local before = c.drawn
  c.at(40)
  assert(#before == #c.drawn)
  for i, d in ipairs(before) do assert(d.x == c.drawn[i].x and d.y == c.drawn[i].y) end
  c.env.Slopify.setLevel(100)
  for t = 41, 80 do c.at(t) end
  for t = 5, 20 do c.at(t) end
  assert(#c.drawn == 0)
end)
