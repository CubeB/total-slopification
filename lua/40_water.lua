-- Water: caustics on all of it, and waves that roll in and break on the coasts. btm finds the water and the coasts itself.
local water = {}

if Slopify.water then
  Slopify.on("draw", "water", function()
    water.caustics = Slop(.9, 2)       -- strength, 0 to 3
    water.scale = Slop(20, 14)          -- the size of a caustic cell in pixels: small and dense
    water.surf = Slop(.85, 1)           -- strength of the coast's waves, 0 to 1
    water.reach = Slop(56, 150)         -- how far out they start, in pixels
    Fx.water(water)
  end)
end
