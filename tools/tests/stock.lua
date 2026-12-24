-- On a btm 0.2.0, which has no Fx and tells a script little: the scripts must not ask for more, and what they work out must be right.
local kit = ...
local test, long = kit.test, kit.long

local TANK, GUN = 2, 3
local WEAPONS = [[
// a comment with [BRACKETS] and ID=3;
[ARM_LIGHTLASER] { ID=88; name=Light Laser; rendertype=0; color=232; weaponvelocity=900; areaofeffect=8; [DAMAGE] { default=30; } }
[CANNON] {
	ID=3;
	name=Cannon;
	rendertype=4; ballistic=1; startsmoke=1;
	weaponvelocity=300;
	[DAMAGE]
		{
		default=110;
		}
	}
]]

local function stock(names, setup)
  local off = {stock = true, old = true}
  if names then
    for _, f in ipairs {"10_flares", "20_shockwaves", "30_glow", "40_water", "50_wakes", "60_shake", "62_smoke", "64_tracks", "66_shadows", "67_crisp",
      "69_scorch", "70_wreckage", "71_casings", "72_drop", "73_jets", "74_hitmarkers", "75_nuke", "76_combo", "77_haze", "78_nature",
      "79_nanolathe", "88_lensflares"} do off[f] = true end
    for _, f in ipairs(names) do off[f] = nil end
  end
  return kit.client(off, function(env, c)
    c.files = {["weapons/weapons.tdf"] = WEAPONS}
    if setup then setup(env, c) end
  end)
end
local function tank(t)
  local u = {id = 1, type = TANK, x = 1500, z = 1500, h = 70, heading = 0, building = false, owner = 0, health = 100, own = true, allied = true, kills = 0,
    moving = false, bank = 0}
  for k, v in pairs(t) do u[k] = v end
  return u
end

test("btm 0.2.0: the weapons' files tell how a shot looks, and a name does where there is none", function()
  local c = stock({})
  local laser, gun = c.env.WeaponDefs[88], c.env.WeaponDefs[3]
  assert(laser.kind == 0 and laser.colour == 232 and laser.damage == 30 and laser.velocity == 30 and not laser.startSmoke)
  assert(gun.kind == 4 and gun.damage == 110 and gun.startSmoke and gun.ballistic and gun.area == 32)
  local other = stock({}, function(env) env.WeaponDefs = {{name = "BIG_LASER", area = 8}, {name = "CORE_ROCKET", area = 60}} end)
  assert(other.env.WeaponDefs[1].kind == 0 and other.env.WeaponDefs[2].kind == 1 and other.env.WeaponDefs[3] == nil)
end)

test("btm 0.2.0: a shot starts at its shooter, flies as one, and bursts where it ends", function()
  local c = stock({})
  local S = c.env.Slopify
  c.boats = {tank {}}
  c.draw(10)
  c.shots = {{weapon = GUN, x = 1510, z = 1500, h = 90}}
  c.draw(11)
  local fired, n = S.fired()
  assert(n == 1 and fired[1].x == 1500 and fired[1].z == 1500 and fired[1].shot.own and fired[1].kind == 4)
  for t = 12, 20 do
    c.shots[1].x = c.shots[1].x + 10
    c.draw(t)
    assert(select(2, S.fired()) == 0, "one shot was taken for two")
  end
  assert(#S.blasts() == 0)
  c.shots = {}
  c.draw(21)
  local b = S.blasts()
  assert(#b == 1 and math.abs(b[1].x - 1605) <= 1 and b[1].z == 1500 and not b[1].splash)
  for t = 22, 90 do c.draw(t) end
  assert(#S.blasts() == 0, "a burst that never ends")
end)

test("btm 0.2.0: what goes out of sight neither bursts nor dies", function()
  local c = stock({})
  local S = c.env.Slopify
  c.hidden = function(x) return x > 1600 end
  c.boats, c.shots = {tank {id = 2, x = 1700, own = false, allied = false, health = 5}}, {{weapon = GUN, x = 1650, z = 1500, h = 90}}
  c.draw(10)
  c.boats, c.shots = {}, {}
  c.draw(11)
  assert(#S.blasts() == 0 and #S.deaths() == 0)
end)

test("btm 0.2.0: a hit is the player's own shot at an enemy that lost health, a kill counts by the unit's kills", function()
  local c = stock({})
  local S = c.env.Slopify
  local mine, enemy = tank {}, tank {id = 2, x = 1540, owner = 1, own = false, allied = false}
  c.boats = {mine, enemy}
  c.draw(10)
  c.shots = {{weapon = GUN, x = 1512, z = 1500, h = 80}}
  c.draw(11)
  c.shots, enemy.health = {}, 60
  c.draw(12)
  assert(#S.hits() == 1 and S.hits()[1].damage == 40 and not S.hits()[1].kill and S.hits()[1].target == 2 and #S.deaths() == 0)
  c.draw(13)
  assert(#S.hits() == 0)
  c.shots = {{weapon = GUN, x = 1512, z = 1500, h = 80}}
  c.draw(14)
  c.shots, c.boats, mine.kills = {}, {mine}, 1
  c.draw(15)
  assert(#S.deaths() == 1 and S.deaths()[1].byMe and S.deaths()[1].owner == 1 and #S.hits() == 1 and S.hits()[1].kill)
  -- one that dies of something else is no kill of the player's
  c.boats = {mine, tank {id = 3, x = 1800, owner = 1, own = false, allied = false, health = 10}}
  c.draw(30)
  c.boats = {mine}
  c.draw(31)
  assert(#S.deaths() == 1 and not S.deaths()[1].byMe)
end)

test("btm 0.2.0: a unit that is healthy and vanishes with no burst has not died", function()
  local c = stock({})
  c.boats = {tank {id = 2, own = false, allied = false}}
  c.draw(10)
  c.boats = {}
  c.draw(11)
  assert(#c.env.Slopify.deaths() == 0)
end)

test("btm 0.2.0: which fly, and how fast each is", function()
  local c = stock({})
  local plane = tank {type = 4, h = 200}
  c.boats = {plane, tank {id = 2}}
  c.draw(10)
  plane.x = plane.x + 8
  c.draw(12)
  local v = c.env.Slopify.units()
  assert(v.flying[1] and not v.flying[2] and v.speed[1] == 120 and v.speed[2] == 0 and v.moving[1] and not v.moving[2] and v.built[1] == 1000)
end)

test("btm 0.2.0: the shake moves the camera and puts it back exactly, and never while the mouse is at work", function()
  local held = false
  local c = stock({}, function(env, c)
    local state = env.UI.state
    env.UI.state = function() local s = state() s.left = held return s end
  end)
  local P = c.env.Paint
  local function frame(t, x, y)
    P.shake(x, y, 0)
    c.draw(t)
  end
  c.camera = {1000, 1000}
  c.draw(9)
  local moved = false
  for t = 10, 30 do
    frame(t, 40 * (-1) ^ t, 11)
    moved = moved or c.camera[1] ~= 1000
  end
  frame(31, 0, 0)
  frame(32, 0, 0)
  assert(moved and c.camera[1] == 1000 and c.camera[2] == 1000, "the camera wandered off to " .. c.camera[1] .. ", " .. c.camera[2])
  held = true
  local moves = #c.moves
  for t = 33, 40 do frame(t, 50, 50) end
  assert(#c.moves == moves)
end)

test("btm 0.2.0: each layer has its part, and nothing is drawn over a covered view", function()
  local c = stock()
  for t = 1, 60 do kit.battle(c, t) c.draw(t) end
  local k = c.kinds
  assert(k["drawground/dots"] and k["drawworld/images"] and k["drawworld/dots"], "a layer is empty")
  c.covered = true
  local before = c.drawn
  c.draw(61)
  assert(c.drawn == before)
end)

for _, level in ipairs {0, 50, 101} do
  long("btm 0.2.0: a huge battle at level " .. level .. " keeps to its limits", function()
    local c = stock()
    c.env.Slopify.setLevel(level)
    local most, things = 0, 0
    for t = 1, 240 do
      kit.battle(c, t)
      local before = c.drawn
      c.draw(t)
      most, things = math.max(most, c.firings), math.max(things, c.drawn - before)
    end
    local p = kit.peak
    print(("      level %d: at most %dk instructions a frame of 4000k (frame %d, drawground %d, drawworld %d, of 1000k each; a load %dk of 10000k), %d things drawn, %d images held")
      :format(level, most, p.frame, p.drawground, p.drawworld, p.load, things, c.images))
    assert(things < 40000 and c.images <= 256)
  end)
end

-- An aircraft of 60 faces with 1000 dots, which is what the game's own come to.
local function plane()
  local head, body, faces = 52, {}, 60
  local corners, prims, name = {}, {}, "metal3c\0"
  local cornersAt = head + #name
  local listsAt = cornersAt + faces * 4 * 12
  local primsAt = listsAt + faces * 8
  local lists = {}
  for i = 0, faces - 1 do
    -- a drum: half of its faces show, however it lies
    local a, b, z = i % 20 * math.pi / 10, (i % 20 + 1) * math.pi / 10, i // 20 * 14 - 21
    for _, p in ipairs {{a, z}, {b, z}, {b, z + 14}, {a, z + 14}} do
      corners[#corners + 1] = string.pack("<i4i4i4", math.floor(math.cos(p[1]) * 12 * 65536), math.floor(math.sin(p[1]) * 12 * 65536), p[2] * 65536)
    end
    lists[#lists + 1] = string.pack("<I2I2I2I2", i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 3)
    prims[#prims + 1] = string.pack("<i4i4i4i4i4i4i4i4", 0, 4, 0, listsAt + i * 8, head, 0, 0, 0)
  end
  return string.pack("<i4i4i4i4i4i4i4i4i4i4i4i4i4", 1, faces * 4, faces, -1, 0, 0, 0, head, 0, cornersAt, primsAt, 0, 0)
    .. name .. table.concat(corners) .. table.concat(lists) .. table.concat(prims)
end

long("btm 0.2.0: twenty aircraft that spin down in a huge battle keep to its limits", function()
  local c = stock()
  c.files["objects3d/" .. c.env.UnitDefs[4].unitname:lower() .. ".3do"] = plane()
  local S = c.env.Slopify
  S.setLevel(101)
  local model = S.model(4)
  assert(model and model.n == 60, "no model")
  local shown, most, frames = 0, 0, 0
  local draw = S.drawModel
  S.drawModel = function(...) shown = shown + 1 return draw(...) end
  -- 40 fly over the battle; from tick 40 on one is shot down each tick, for 20 ticks, and then the others
  local planes = {}
  for i = 1, 40 do
    planes[i] = tank {id = 9000 + i, type = 4, owner = 1, own = false, allied = false, x = 1080 + i % 10 * 60, z = 1080 + i // 10 * 60, h = 330}
  end
  for t = 1, 120 do
    kit.battle(c, t)
    local all, deaths, dead = {table.unpack(c.boats)}, S.deaths, nil
    if t % 40 < 20 and t >= 40 then dead = table.remove(planes) end
    for _, p in ipairs(planes) do
      p.x = p.x + 3
      all[#all + 1] = p
    end
    c.boats = all
    if dead then
      S.deaths = function()
        local list = {table.unpack(deaths())}
        list[#list + 1] = {id = dead.id, type = 4, owner = 1, x = dead.x, y = dead.h, z = dead.z, byMe = true}
        return list
      end
    end
    shown = 0
    c.draw(t)
    S.deaths = deaths
    most, frames = math.max(most, shown), frames + (shown > 0 and 1 or 0)
  end
  local p = kit.peak
  print(("      at most %d aircraft in a frame, in %d frames: drawworld %d of 1000k"):format(most, frames, p.drawworld))
  assert(most >= 10 and frames > 40 and c.images <= 256)
end)
