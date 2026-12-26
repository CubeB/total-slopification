-- On a btm that tells how long ago a unit was damaged and which picture an explosion has, hits and deaths are worked out as the FX version's
-- View.hits and View.deaths were.
local kit = ...
local test = kit.test

local TANK, GUN, BIG = 2, 3, 4                     -- a unit type, its weapon, and the weapon that it dies with
local SHOT, WET, BLAST, OTHER = 11, 12, 21, 31     -- pictures of explosions

local function client()
  local off = {told = true}
  for _, f in ipairs {"10_flares", "20_shockwaves", "30_glow", "40_water", "50_wakes", "60_shake", "62_smoke", "64_tracks", "66_shadows", "67_crisp", "68_debris",
    "69_scorch", "70_wreckage", "71_casings", "72_drop", "73_jets", "74_hitmarkers", "75_nuke", "76_combo", "77_haze", "78_nature", "79_nanolathe", "80_panel",
    "86_slop101", "88_lensflares"} do off[f] = true end
  local c = kit.client(off, function(env)
    local pictures = {[GUN] = {SHOT, WET}, [BIG] = {BLAST, -1}}
    env.WeaponDefs = setmetatable({}, {__index = function(_, i)
      local p = pictures[i] or {OTHER, -1}
      return {kind = 4, damage = 30, startSmoke = false, name = "GUN", area = 32, explosionPicture = p[1], waterPicture = p[2]}
    end})
    env.UnitDefs[TANK].explodeAs, env.UnitDefs[TANK].selfDestructAs = BIG, 0
    env.View.sightGrid = function() return ("\2"):rep(64 * 64), 64, 64 end
  end)
  c.S = c.env.Slopify
  return c
end
local function tank(t)
  local u = {id = 2, type = TANK, x = 1600, z = 1500, h = 70, heading = 0, building = false, owner = 1, health = 100, own = false, allied = false, moving = false, bank = 0,
    flying = false, speed = 0, built = 1000, damaged = 0}
  for k, v in pairs(t or {}) do u[k] = v end
  return u
end
-- A shot of the player's that flies to the right, 10 pixels a tick, fired at tick 10 from x = 1500.
local function shot(tick, t)
  local s = {weapon = GUN, kind = 4, x = 1500 + 10 * (tick - 10), z = 1500, h = 90, sx = 1500, sz = 1500, sh = 90, startSeen = true, tick = 10, color = -1, own = true}
  for k, v in pairs(t or {}) do s[k] = v end
  return s
end
local function burst(id, x, picture, t)
  local b = {id = id, x = x, z = 1500, h = 80, frame = 0, size = 30, splash = false, picture = picture}
  for k, v in pairs(t or {}) do b[k] = v end
  return b
end
-- The shot flies until tick 18, and at 19 it is gone: what then happened is in `t`.
local function strike(t)
  local c = client()
  c.boats = t.before or {tank()}
  for tick = 10, 18 do
    c.shots = {shot(tick, t.shot)}
    c.draw(tick)
    assert(#c.S.hits() == 0 and #c.S.deaths() == 0)
  end
  c.shots, c.boats, c.explosions = {}, t.after, t.bursts or {}
  c.draw(19)
  return c, c.S.hits(), c.S.deaths()
end

test("damage told: a hit is an own shot that is gone at an enemy that was damaged, where its picture began", function()
  local c, hits, deaths = strike {after = {tank {health = 60, damaged = 200}}, bursts = {burst(5, 1592, SHOT)}}
  assert(#hits == 1 and #deaths == 0)
  local h = hits[1]
  assert(h.x == 1592 and h.z == 1500 and h.target == 2 and h.type == TANK and h.weapon == GUN and h.damage == 40 and h.kill == false)
  -- in one tick only
  c.boats = {tank {health = 60, damaged = 199}}
  c.draw(20)
  assert(#c.S.hits() == 0)
end)

test("damage told: with no picture the place is the unit's", function()
  local _, hits = strike {after = {tank {health = 60, damaged = 200}}, bursts = {burst(5, 1592, OTHER)}}
  assert(#hits == 1 and hits[1].x == 1600)
end)

test("damage told: none for another's shot, for a friend, nor when nobody was damaged", function()
  local hurt = {health = 60, damaged = 200}
  local _, hits = strike {after = {tank(hurt)}, shot = {own = false}, bursts = {burst(5, 1592, SHOT)}}
  assert(#hits == 0, "another's shot")
  _, hits = strike {before = {tank {allied = true}}, after = {tank {allied = true, health = 60, damaged = 200}}, bursts = {burst(5, 1592, SHOT)}}
  assert(#hits == 0, "a friend")
  _, hits = strike {before = {tank {damaged = 100}}, after = {tank {damaged = 99}}, bursts = {burst(5, 1592, SHOT)}}
  assert(#hits == 0, "one that only was damaged long ago")
  _, hits = strike {before = {tank {x = 1900}}, after = {tank {x = 1900, health = 60, damaged = 200}}, bursts = {burst(5, 1592, SHOT)}}
  assert(#hits == 0, "one that is far away")
end)

test("damage told: a unit that is gone where its own explosion began has died, by the player's hand after a hit", function()
  local _, hits, deaths = strike {after = {}, bursts = {burst(5, 1592, SHOT), burst(6, 1600, BLAST)}}
  assert(#deaths == 1 and deaths[1].id == 2 and deaths[1].byMe == true and deaths[1].x == 1600 and deaths[1].owner == 1)
  assert(#hits == 1 and hits[1].kill == true and hits[1].damage == 100)
  _, hits, deaths = strike {after = {}, shot = {own = false}, bursts = {burst(6, 1600, BLAST)}}
  assert(#deaths == 1 and deaths[1].byMe == false and #hits == 0)
end)

test("damage told: one that is only gone, or beside another's explosion, has not died", function()
  for _, bursts in ipairs {{}, {burst(6, 1600, OTHER)}, {burst(6, 1700, BLAST)}} do
    local _, hits, deaths = strike {after = {}, bursts = bursts}
    assert(#hits == 0 and #deaths == 0)
  end
end)

test("damage told: the damage is shared by the hits that came together, and the last one kills", function()
  local c = client()
  c.boats = {tank()}
  for tick = 10, 18 do
    c.shots = {shot(tick), shot(tick, {z = 1504, sz = 1504})}
    c.draw(tick)
  end
  c.shots, c.boats, c.explosions = {}, {tank {health = 0, damaged = 200}}, {burst(5, 1592, SHOT)}
  c.draw(19)
  local hits = c.S.hits()
  assert(#hits == 2 and hits[1].damage == 50 and hits[2].damage == 50 and not hits[1].kill and hits[2].kill)
end)
