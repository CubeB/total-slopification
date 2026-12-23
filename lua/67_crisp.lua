-- Crisp pixels: no anti-aliasing on units and terrain. The level of slop has no say in it. Without the call btm smooths as the game does.
if Fx.crisp then
  Slopify.on("draw", "crisp", function() Fx.crisp(true) end)
end
