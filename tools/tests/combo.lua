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
  c.shouts = {}               -- the volumes of the triple kill's shout, which is not among the sounds
  c.loud = {}                 -- the volumes of those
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
    if path == "sounds/slop_triple.wav" then c.shouts[#c.shouts + 1] = volume else c.sounds[#c.sounds + 1], c.loud[#c.loud + 1] = path, volume end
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
  for t = -700, 30 do c.at(t) end                      -- the colours are matched and the words made meanwhile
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

-- Runs a frame for each tick from one to another, with so many kills at the ticks of `at`; says in how many the phrase was there, and the
-- columns of it that were seen in the first and the last of them.
local PHRASE = 368            -- the width of its picture
local STAYS = 138             -- the ticks of the shout, and of the phrase
local function run(c, from, to, at)
  local shown, first, final = 0, nil, nil
  for t = from, to do
    if at[t] then c.deaths = kills(at[t]) end
    c.at(t)
    local seen, above = 0, 0
    for _, f in ipairs(c.fills) do if f[3] - f[1] == 144 then above = f[4] end end      -- the bar's frame
    for _, d in ipairs(c.drawn) do
      -- a word that has slammed on; while it is larger it may cover anything
      if d.image.w ~= PHRASE and d.image.w ~= 440 and d.clip then above = math.max(above, d.clip[4] < c.height - 32 and d.clip[4] or 0) end
      if d.image.w ~= PHRASE and d.image.w ~= 440 and not d.clip and d.image.h < 112 then above = math.max(above, d.y + d.image.h) end
    end
    for _, d in ipairs(c.drawn) do
      if d.image.w == PHRASE then
        seen = seen + d.clip[3] - d.clip[1]
        assert(d.y >= above, "it covers the count or a word")
        assert(d.x >= 128 and d.x + PHRASE <= c.width and d.y + d.image.h <= c.height - 32, "outside the view")
      end
    end
    if seen > 0 then shown, first, final = shown + 1, first or seen, seen end
  end
  return shown, first, final
end

test("the third kill has a shout and its phrase, once, and no other kill has", function()
  for _, level in ipairs {0, 50, 100, 101} do
    local c = start(level)
    assert(run(c, 31, 90, {[31] = 1, [60] = 1}) == 0 and #c.shouts == 0, "not at two")
    -- word by word, and it is there as long as the shout, which outlasts the combo
    local shown, first, final = run(c, 91, 300, {[91] = 1})
    assert(shown == STAYS and first < PHRASE / 3 and final == PHRASE, shown)
    assert(#c.shouts == 1 and c.shouts[1] == 1)
    -- the next combo has its own
    local at = {[501] = 3}
    for t = 531, 1500, 30 do at[t] = 1 end
    assert(run(c, 301, 1500, at) == STAYS and #c.shouts == 2, "and none later")
  end
end)

test("kills that follow neither cut the shout nor its phrase; the words are quieter meanwhile", function()
  for _, level in ipairs {0, 50, 100, 101} do
    local c = start(level)
    local at = {[31] = 3}
    for t = 33, 160, 3 do at[t] = 1 end
    assert(run(c, 31, 400, at) == STAYS)
    assert(#c.shouts == 1 and c.shouts[1] == 1 and #c.sounds >= 6)
    local quiet = c.loud[1]
    for i = 1, 5 do assert(c.loud[i] == quiet) end
    run(c, 401, 700, {[601] = 2})
    assert(c.loud[#c.loud] > 2 * quiet, "loud again after it")
  end
  local c = start(0)
  assert(run(c, 31, 90, {[31] = 6}) == 0 and #c.shouts == 0, "the word was never there")
end)

test("a second triple during the shout doesn't start another, and a match loaded again has none of it", function()
  local c = start(0)
  assert(run(c, 31, 400, {[31] = 3, [138] = 3}) == STAYS and #c.shouts == 1)
  c = start(0)
  run(c, 31, 60, {[31] = 3})
  assert(run(c, 5, 25, {}) == 0 and #c.shouts == 1)
end)

test("the shout is silent with the sounds or the combo off, and one that isn't there is no error", function()
  for _, name in ipairs {"sounds", "combo"} do
    local c = start(50)
    c.env.Slopify.off[name] = true
    local shown = run(c, 31, 90, {[31] = 3})
    assert(#c.shouts == 0 and #c.sounds == 0 and (shown > 25) == (name == "sounds"))
  end
  local c = start(50)
  c.env.Client.sound = function() return false end
  assert(run(c, 31, 90, {[31] = 3}) > 25)
end)

test("a word jolts the view once as it hits, by 60_shake.lua, and never shakes it by itself", function()
  for _, there in ipairs {true, false} do
    local c = start(50)
    local jolts = {}
    if there then c.env.Slopify.knock = function(y) jolts[#jolts + 1] = y end end
    for t = 31, 160 do
      if t == 31 then c.deaths = kills(2) elseif t == 100 then c.deaths = kills(2) end
      assert(not c.at(t).shake)
      if t == 60 then assert(#jolts == (there and 1 or 0)) end
    end
    assert(not there and #jolts == 0 or #jolts == 2 and jolts[2] > jolts[1] and jolts[1] > 0)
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
      assert(#c.sounds >= 7 and c.most < 8.5e6, #c.sounds .. " " .. c.most)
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
