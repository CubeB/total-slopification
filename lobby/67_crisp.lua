-- Crisp pixels: no anti-aliasing on units and terrain. The level of slop has no say in it. Without the call btm smooths as the game does.
if Paint.crisp then
  Slopify.on("draw", "crisp", function() Paint.crisp(true) end)
end
