-- How much slop: one level from 0 to 101, set by the panel's slider (80_panel.lua), that every effect is scaled by.
--
-- The level and the effects switched off are kept between matches where btm can; until something was saved, the level is the
-- setting `slopification`.
local LEVEL_SETTING = 10  -- its place among mod.json's settings
local SOUND_SETTING = 25  -- and that of `sounds`
local N = Slopify

N.families = {"flares", "shockwaves", "glow", "water", "wakes", "shake", "smoke", "tracks", "shadows",
  "drop", "wreckage", "lensflares", "crisp", "hitmarkers", "combo", "scorch", "casings", "jets", "nuke", "haze", "nature", "nanolathe", "sounds"}

-- A tunable: its value at level 0 (plainly over the top) and at level 100 (absurd), and in between.
function Slop(at0, at100) return at0 + (at100 - at0) * N.power end

-- 101 is the slider's hidden notch (86_slop101.lua), where the rest goes on to what 110 would be.
function N.setLevel(level)
  N.level = math.max(0, math.min(101, math.floor(level + .5)))
  N.power = N.level > 100 and 1.1 or N.level / 100
end
N.setLevel(50)


-- "slop 1 level=50 wakes=0": the version, the level and the effects that are off.
function N.save()
  if not Client.save then return end
  local words = {"slop 1", "level=" .. N.level}
  for _, name in ipairs(N.families) do
    if N.off[name] then words[#words + 1] = name .. "=0" end
  end
  Client.save(table.concat(words, " "))
end

-- Plays a sound of the mod's own as Client.sound does, unless the player has switched them off: btm's own switch doesn't reach them.
local quiet = Client.setting(SOUND_SETTING)
quiet = quiet == false or quiet == 0
function N.sound(path, volume, x, z)
  if quiet or N.off.sounds or not Client.sound then return false end
  return Client.sound(path, volume, x, z)
end
if not quiet and Client.sound then N.on("frame", "sounds", function() end) end      -- so that the panel has its switch

local setting = Client.setting(LEVEL_SETTING)
if math.type(setting) == "integer" then N.setLevel(setting) end

local ok, saved = pcall(function() return Client.saved and Client.saved() end)
if ok and type(saved) == "string" and saved:find("^slop 1 ") then
  for name, value in saved:gmatch("(%a+)=(%d+)") do
    if name == "level" then N.setLevel(tonumber(value)) end
    for _, family in ipairs(N.families) do
      if name == family then N.off[name] = value == "0" or nil end
    end
  end
end
