-- Water: clear shallows at the coasts that go over into the deep, caustics in them, a slow swell far out, and waves that roll in and
-- break. btm finds the water and the coasts itself, and takes the shallows' colours from the map's own.
local water, clear = {}, nil

if Slopify.water then
  Slopify.on("draw", "water", function()
    water.caustics = Slop(.9, 2)       -- strength, 0 to 3
    water.scale = Slop(20, 14)          -- the size of a caustic cell in pixels: small and dense
    water.surf = Slop(.85, 1)           -- strength of the coast's waves, 0 to 1
    water.reach = Slop(56, 150)         -- how far out they start, in pixels
    water.shallows = clear and Slop(.8, 1) or nil   -- how much of the coast is drawn as clear shallows, 0 to 1
    if clear == nil then                -- whether this btm has them
      water.shallows = .8
      clear = pcall(Paint.water, water)
      if not clear then water.shallows = nil end
    end
    Paint.water(water)
  end)
end
