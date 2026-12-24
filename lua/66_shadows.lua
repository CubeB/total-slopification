-- Shadows: units and features throw soft ones, by the sun and by the lights of the battle. btm draws them.
if Paint.shadows then
  Slopify.on("draw", "shadows", function()
    Paint.shadows(Slop(.5, .85), Slop(3, 7), true)         -- strength, softness in pixels, and that lights throw them too
  end)
end
