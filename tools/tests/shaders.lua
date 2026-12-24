-- With a btm that runs the mod's shaders: what they are sent must say what the effects asked for, and the painter must do the part of any that
-- doesn't run.
local kit = ...
local test, long = kit.test, kit.long
local NAMES = {"land.wgsl", "light.wgsl", "smoke.wgsl", "warp.wgsl", "lens.wgsl"}

local function client(setup)
  return kit.client({stock = true, old = true, shaders = true}, setup)
end
local function numbers(bytes)
  local out = {}
  for i = 1, #(bytes or "") // 4 do out[i] = string.unpack("<f", bytes, i * 4 - 3) end
  return out
end
local function two(v) v = math.tointeger(v) return v >> 12, v & 4095 end
-- The things of a tiled shader: each with its four numbers, and the tiles that name it.
local function things(bytes)
  local v = numbers(bytes)
  local n, across, down = math.tointeger(v[1] or 0), math.tointeger(v[2] or 0), math.tointeger(v[3] or 0)
  local out = {across = across, down = down, strength = v[4]}
  for i = 1, n do
    local k = 4 + across * down * 8 + (i - 1) * 4
    out[i] = {v[k + 1], v[k + 2], v[k + 3], v[k + 4], tiles = {}}
  end
  for tile = 0, across * down - 1 do
    for word = 0, 7 do
      local bits = math.tointeger(v[5 + tile * 8 + word] or 0)
      assert(bits < 1 << 24)
      for b = 0, 23 do
        if bits >> b & 1 == 1 then out[word * 24 + b + 1].tiles[tile] = true end
      end
    end
  end
  return out
end
-- What a script asks Paint for in a frame's "draw2".
local function asks(c, fn) c.env.Slopify.on("draw2", "test", fn) end
local function quiet(c) for _, name in ipairs {"water", "nature", "glow"} do c.env.Slopify.off[name] = true end end

test("shaders: a light goes to the shader with its place, height, reach and colour, and to the tiles it reaches", function()
  local c = client()
  quiet(c)
  local N = c.env.Slopify
  asks(c, function() N.light(128 + 100, 32 + 50, 40, 1, .5, .25, 90) N.lightRow(128 + 300, 32 + 200, 80, 60, -30, 0, 6, 45, .5, 0, 0, 1, 1, 1, 1) end)
  c.draw(1) c.draw(2)
  local l = things(c.sent["light.wgsl"])
  assert(#l == 2, #l)
  local beam, light = l[1], l[2]
  local x, y = two(light[1])
  assert(x - 128 == 100 and y - 128 == 50 and math.tointeger(light[2]) == 90 << 10 | 40)
  local rgb = math.tointeger(light[3])
  assert(rgb >> 16 == 64 and rgb >> 8 & 255 == 32 and rgb & 255 == 16)
  x, y = two(beam[1])
  local dx, dy = two(beam[4])
  assert(x - 128 == 300 and y - 128 == 200 and dx - 2048 == 60 and dy - 2048 == -30)
  -- every tile that a light's circle touches knows it
  local w, h = (c.width - 128) / l.across, (c.height - 64) / l.down
  for tile = 0, l.across * l.down - 1 do
    local left, top = tile % l.across * w, tile // l.across * h
    local fx, fy = math.max(left, math.min(left + w, 100)) - 100, math.max(top, math.min(top + h, 50)) - 50
    if fx * fx + fy * fy < 40 * 40 then assert(light.tiles[tile], "a tile misses a light") end
  end
  assert(not c.kinds["drawworld/images"], "the painter drew it too")
end)

test("shaders: smoke has its place, size and thickness, the strongest when there is too much", function()
  local c = client()
  quiet(c)
  asks(c, function()
    local x, r = {}, {}
    for i = 1, 300 do x[i], r[i] = 200 + i, i <= 192 and 40 or 8 end
    c.env.Paint.puffs(x, 200, 77, r, .5, .6, .5, .4, 3, 300)
  end)
  c.draw(1) c.draw(2)
  local l = things(c.sent["smoke.wgsl"])
  assert(#l == 192)
  for i = 1, 192 do
    local how = math.tointeger(l[i][2])
    assert(two(l[i][1]) - 128 == 200 + i - 128 and how >> 14 == 40 and how >> 8 & 63 == 32 and l[i][4] == 77 and next(l[i].tiles))
  end
end)

test("shaders: rings, hot air and the shake go to one shader, and the camera stays", function()
  local c = client()
  quiet(c)
  c.camera = {1000, 1000}
  local P = c.env.Paint
  asks(c, function()
    P.ring(228, 132, 90, 30, 7)
    P.hazes({328}, {232}, {80}, {50}, {1.5}, 1)
    P.shake(6, -4, .02)
  end)
  c.draw(1) c.draw(2) c.draw(3)
  local l, v = things(c.sent["warp.wgsl"]), numbers(c.sent["warp.wgsl"])
  assert(#l == 2 and v[#v - 3] == 6 and v[#v - 2] == -4 and math.abs(v[#v - 1] - .02) < 1e-6)
  assert(l[1][1] == 100 and l[1][2] == 100 and l[1][3] == 90 << 12 | 30 and l[1][4] == 7 and l[1].tiles[0])
  assert(l[2][1] == 200 and l[2][2] == 200 and l[2][3] == 50 << 12 and l[2][4] == 1.5 and next(l[2].tiles))
  assert(#c.moves == 0 and not c.kinds["drawworld/circle"])
end)

test("shaders: a ring is in every tile that its band crosses, and not in those inside it", function()
  local c = client()
  quiet(c)
  asks(c, function() c.env.Paint.ring(128 + 900, 32 + 500, 460, 20, 7) end)
  c.draw(1) c.draw(2)
  local l = things(c.sent["warp.wgsl"])
  local w, h = (c.width - 128) / l.across, (c.height - 64) / l.down
  local inside = 0
  for tile = 0, l.across * l.down - 1 do
    local hit = false
    for y = 0, h - 1, 4 do
      for x = 0, w - 1, 4 do
        local dx, dy = tile % l.across * w + x - 900, tile // l.across * h + y - 500
        if math.abs(math.sqrt(dx * dx + dy * dy) - 460) < 20 then hit = true end
      end
    end
    if hit then assert(l[1].tiles[tile], "a tile misses the ring") elseif not l[1].tiles[tile] then inside = inside + 1 end
  end
  assert(inside > 0)
end)

test("shaders: water, wind, flares and a flash are sent, and nothing when there is nothing", function()
  local c = client()
  for _, name in ipairs {"nature", "glow"} do c.env.Slopify.off[name] = true end
  c.draw(1) c.draw(2)
  local v = numbers(c.sent["land.wgsl"])
  assert(#v == 8 and v[1] > 0 and v[2] > 0 and v[5] == 0 and v[8] == 0)
  for _, name in ipairs {"light.wgsl", "smoke.wgsl", "warp.wgsl", "lens.wgsl"} do assert(not c.sent[name], name) end
  local P = c.env.Paint
  asks(c, function()
    P.flare(228, 132, 80, 1, 1, .5, .25)
    P.grade {flash = {1, .9, .8, .5}}
    P.wind(1.5, 0)
    P.gust(328, 132, 500, 200, 2)
  end)
  c.draw(3)
  v = numbers(c.sent["lens.wgsl"])
  assert(#v == 12 and v[1] == 0 and v[2] == 1 and v[3] == 1 and v[8] == .5 and v[9] == 100 and v[11] == 80 and v[12] == 64 << 16 | 32 << 8 | 16)
  v = numbers(c.sent["land.wgsl"])
  assert(#v == 12 and v[5] == 1.5 and v[6] == 1 and v[8] == 1 and v[9] == 200 and v[11] == 500 << 12 | 200)
end)

for _, why in ipairs {"unavailable", "off", "failed", "slow", "waiting"} do
  test("shaders: with one " .. why .. ", the painter does its part and no other", function()
    local c = client()
    quiet(c)
    c.states["light.wgsl"] = why
    asks(c, function()
      c.env.Slopify.light(228, 82, 40, 1, .5, .25, 90)
      c.env.Paint.ring(228, 132, 90, 30, 7)
    end)
    c.draw(1) c.draw(2)
    assert(not c.sent["light.wgsl"] and c.sent["warp.wgsl"] and c.kinds["drawworld/images"] and not c.kinds["drawworld/circle"])
  end)
end

test("shaders: a zoomed or scaled view has them too, and what is at its far edge gets there", function()
  for _, zoomed in ipairs {{"zoom", .28, 3712, 2096}, {"zoom", 2, 448, 352}, {"scale", 1.5, 896, 704}} do
    local c = client(function(env)
      local state = env.UI.state
      env.UI.state = function() local s = state() s[zoomed[1]], s.viewW, s.viewH = zoomed[2], zoomed[3], zoomed[4] return s end
    end)
    quiet(c)
    c.camera = {1000, 1000}
    local x, y = 128 + zoomed[3] - 20, 32 + zoomed[4] - 20
    asks(c, function() c.env.Paint.ring(x, y, 90, 30, 7) c.env.Paint.shake(20, 20, 0) end)
    c.draw(1) c.draw(2)
    assert(c.sent["warp.wgsl"] and #c.moves == 0 and not c.kinds["drawworld/circle"])
    local found
    for at = 1, #c.sent["warp.wgsl"], 16 do
      local a, b = string.unpack("<ff", c.sent["warp.wgsl"], at)
      if math.abs(a - (zoomed[3] - 20)) < 1 and math.abs(b - (zoomed[4] - 20)) < 1 then found = true end
    end
    assert(found, "the ring isn't where it was asked for")
  end
end)

test("shaders: a mod packed without them, on a btm that has the calls, uses the painter", function()
  local c = client(function(env) env.Shader.state = function() error("the mod has no shader light.wgsl") end end)
  for t = 1, 20 do kit.battle(c, t) c.draw(t) end
  assert(not next(c.sent) and c.kinds["drawworld/images"])
end)

for _, level in ipairs {0, 50, 101} do
  long("shaders: a huge battle at level " .. level .. " keeps to its limits", function()
    local c = client()
    c.env.Slopify.setLevel(level)
    local most = 0
    for t = 1, 240 do
      kit.battle(c, t)
      c.draw(t)
      most = math.max(most, c.firings)
      for name, bytes in pairs(c.sent) do
        for _, v in ipairs(numbers(bytes)) do assert(v == v and math.abs(v) < 2 ^ 24 + 1, name) end
      end
    end
    local p = kit.peak
    print(("      level %d: at most %dk instructions a frame of 4000k (frame %d, drawground %d, drawworld %d, draw %d, of 1000k each)")
      :format(level, most, p.frame, p.drawground, p.drawworld, p.draw))
    for _, name in ipairs(NAMES) do assert(c.sent[name], name .. " got nothing") end
  end)
end
