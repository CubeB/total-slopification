-- The panel: a small "SLOP" tab in the bottom right corner of the battle view, or a key, opens it. It has the Slopification
-- slider and a switch for each effect. Only what happens on the tab or the panel, or in a drag begun there, is kept from the game.
local KEY_SETTING = 11                              -- its place among mod.json's settings
local KEYS = {[0] = 186, 222}                       -- ; and ', which the game and btm's own mods don't use. btm-playtest keeps F9
local LEFT = 1
local WHEEL_STEP = 5
-- Past the slider's end lies 101. A drag gets there only when pushed on this far, and the wheel after so many more turns.
local PUSH, TURNS = 26, 3
local SAVE_AFTER = 500                              -- milliseconds after the last turn of the wheel
local WORDS = {{101, "class is in session"}, {100, "EXTREME SLOP"}, {80, "ultra slop"}, {60, "mega slop"}, {40, "sloppier"}, {20, "sloppy"}, {0, "very slop"}}
local N = Slopify
local ROWS = (#N.families + 1) // 2
-- Sizes in pixels, for a view less than 700 high; larger ones scale them up.
local PAD, ROW, SWITCHES_TOP, BOX = 8, 16, 58, 9
local WIDTH, HEIGHT = 210, SWITCHES_TOP + ROWS * ROW + PAD
local BIG, CELL = 48, 8                              -- the room above for the large "101", and its pixels
local TAB_WIDTH, TAB_HEIGHT, GAP = 44, 16, 4
local TRACK_TOP, TRACK_HEIGHT, KNOB = 24, 8, 4

local KEY = KEYS[Client.setting(KEY_SETTING) or 0]
local open, dragging = false, false
local turns = 0                                     -- of the wheel past the end
local saveAt                                        -- when the wheel's change is to be saved

local function inside(r, x, y) return x >= r.x0 and x < r.x1 and y >= r.y0 and y < r.y1 end

local function show(on)
  open = on
  N.still = on                                      -- 60_shake.lua holds the view still
end

-- Where everything is, or nil when the panel and its tab aren't there.
local function layout(ui)
  if ui.covered or ui.dialog then return nil end
  local k = ui.viewH < 700 and 1 or ui.viewH < 1300 and 1.5 or 2
  local right, bottom = ui.viewX + ui.viewW - GAP, ui.viewY + ui.viewH - GAP
  local l = {k = k, font = k == 1 and "small" or "normal"}
  l.tab = {x0 = right - TAB_WIDTH * k // 1, y0 = bottom - TAB_HEIGHT * k // 1, x1 = right, y1 = bottom}
  if open then
    local x1, y1 = right, l.tab.y0 - GAP
    local x0, y0 = x1 - WIDTH * k // 1, y1 - HEIGHT * k // 1
    l.top = y0
    l.panel = {x0 = x0, y0 = N.level > 100 and y0 - BIG * k // 1 or y0, x1 = x1, y1 = y1}
    l.track = {x0 = x0 + PAD * k // 1, y0 = y0 + TRACK_TOP * k // 1, x1 = x1 - PAD * k // 1, y1 = y0 + (TRACK_TOP + TRACK_HEIGHT) * k // 1}
    -- easier to hit than it looks
    l.slider = {x0 = x0, y0 = l.track.y0 - 6 * k // 1, x1 = x1, y1 = l.track.y1 + 6 * k // 1}
    l.switches = {}
    for i, name in ipairs(N.families) do
      local column, row = (i - 1) % 2, (i - 1) // 2
      local sx, sy = x0 + (PAD + column * (WIDTH - PAD) / 2) * k // 1, y0 + (SWITCHES_TOP + row * ROW) * k // 1
      l.switches[i] = {name = name, x0 = sx, y0 = sy, x1 = sx + (WIDTH / 2 - PAD) * k // 1, y1 = sy + ROW * k // 1}
    end
  end
  return l
end

local function slide(x)
  local l = layout(UI.state())
  if not l or not l.track then return end
  local last = l.track.x1 - 1
  if x >= math.min(last + PUSH * l.k, UI.state().screenW - 1) then return N.setLevel(101) end
  N.setLevel(math.min(100, (x - l.track.x0) / (last - l.track.x0) * 100))
end

local function press(e, l)
  if inside(l.tab, e.x, e.y) then
    if e.button == LEFT then show(not open) end
    return true
  end
  if not l.panel or not inside(l.panel, e.x, e.y) then return end
  if e.button ~= LEFT then return true end
  if inside(l.slider, e.x, e.y) then
    dragging = true
    slide(e.x)
    return true
  end
  for _, s in ipairs(l.switches) do
    if inside(s, e.x, e.y) and N.works(s.name) then
      N.off[s.name] = not N.off[s.name] or nil
      N.save()
    end
  end
  return true
end

N.on("input", "panel", function(e)
  if e.type == "up" then
    -- btm offers a release always, in a dialog too, so a drag can't outlast its button
    if dragging and e.button == LEFT then
      slide(e.x)
      dragging, saveAt = false, nil
      N.save()
      return true
    end
  elseif e.type == "move" then
    if dragging then slide(e.x) end
  elseif e.type == "keydown" then
    if e.key ~= KEY or e.shift or e.ctrl or e.alt then return end
    local ui = UI.state()
    if ui.typing or ui.dialog or ui.covered then return end
    if not e.repeated and not dragging then show(not open) end
    return true
  elseif e.type == "down" or e.type == "wheel" then
    if dragging then return true end
    local l = layout(UI.state())
    if not l then return end
    if e.type == "down" then return press(e, l) end
    if inside(l.tab, e.x, e.y) then return true end
    if l.panel and inside(l.panel, e.x, e.y) then
      if inside(l.slider, e.x, e.y) then
        if N.level < 100 or e.steps < 0 then
          turns = 0
          N.setLevel(math.min(100, math.min(100, N.level) + WHEEL_STEP * e.steps))
        elseif N.level == 100 then
          turns = turns + e.steps
          if turns >= TURNS then N.setLevel(101) end
        end
        saveAt = Client.time() + SAVE_AFTER
      end
      return true
    end
  end
end)

-- The palette's nearest colours to those wanted, found once.
local colours
local function findColours()
  local wanted = {back = {.05, .05, .09}, edge = {.55, .6, .7}, text = {.95, .95, .95}, dim = {.4, .4, .45}, on = {.3, 1, .3},
    low = {.2, .8, .3}, middle = {1, .8, .1}, high = {1, .15, .1}}
  local best = {}
  colours = {}
  for i = 0, 255 do
    local r, g, b = N.paletteColour(i)
    for name, w in pairs(wanted) do
      local d = (r - w[1]) ^ 2 + (g - w[2]) ^ 2 + (b - w[3]) ^ 2
      if not best[name] or d < best[name] then best[name], colours[name] = d, i end
    end
  end
end

local function box(r, fill, edge)
  Draw.fill(r.x0, r.y0, r.x1, r.y1, fill)
  Draw.rect(r.x0, r.y0, r.x1, r.y1, edge)
end

-- The large "101", a drifting rainbow over it.
local ONE, ZERO = {" # ", "## ", " # ", " # ", "###"}, {"###", "# #", "# #", "# #", "###"}
local hues
local function big(p, k)
  if not hues then
    hues = {}
    for h = 0, 23 do
      local a, best = 2 * math.pi * h / 24, nil
      for i = 0, 255 do
        local r, g, b = N.paletteColour(i)
        local d = (r - .5 - .5 * math.cos(a)) ^ 2 + (g - .5 - .5 * math.cos(a + 4.19)) ^ 2 + (b - .5 - .5 * math.cos(a + 2.09)) ^ 2
        if not best or d < best then best, hues[h] = d, i end
      end
    end
  end
  local cell = CELL * k // 1
  local x0, y0 = (p.x0 + p.x1 - 11 * cell) // 2, p.y0 + 5 * k // 1
  for n, digit in ipairs {ONE, ZERO, ONE} do
    for row, line in ipairs(digit) do
      for column = 1, 3 do
        if line:sub(column, column) == "#" then
          local at = (n - 1) * 4 + column - 1
          local x, y = x0 + at * cell, y0 + (row - 1) * cell
          Draw.fill(x, y, x + cell, y + cell, hues[(at + row + Client.time() // 120) % 24])
        end
      end
    end
  end
end

local function draw(l)
  local c, k, p, t = colours, l.k, l.panel, l.track
  box(p, c.back, c.edge)
  if N.level > 100 then big(p, k) end
  Draw.text(p.x0 + PAD * k // 1, l.top + 6 * k // 1, "SLOPIFICATION", c.text, l.font)
  Draw.text(p.x1 - 32 * k // 1, l.top + 6 * k // 1, tostring(N.level), c.text, l.font)

  local hot = N.level < 40 and c.low or N.level < 75 and c.middle or c.high
  local knob = t.x0 + math.floor((t.x1 - 1 - t.x0) * math.min(100, N.level) / 100 + .5)
  box(t, c.back, c.edge)
  if knob > t.x0 + 1 then Draw.fill(t.x0 + 1, t.y0 + 1, knob, t.y1 - 1, hot) end
  local half = KNOB * k // 1
  box({x0 = knob - half, y0 = t.y0 - half, x1 = knob + half + 1, y1 = t.y1 + half}, c.text, c.edge)
  for _, w in ipairs(WORDS) do
    if N.level >= w[1] then
      Draw.text(p.x0 + PAD * k // 1, l.top + 42 * k // 1, w[2], hot, l.font)
      break
    end
  end

  for _, s in ipairs(l.switches) do
    local works = N.works(s.name)
    local side = BOX * k // 1
    local b = {x0 = s.x0, y0 = s.y0 + 2 * k // 1, x1 = s.x0 + side, y1 = s.y0 + 2 * k // 1 + side}
    box(b, works and not N.off[s.name] and c.on or c.back, works and c.edge or c.dim)
    Draw.text(b.x1 + 4 * k // 1, b.y0, s.name, works and c.text or c.dim, l.font)
  end
end

N.on("drawscreen", "panel", function()
  if saveAt and Client.time() >= saveAt then
    saveAt = nil
    N.save()
  end
  local l = layout(UI.state())
  if not l then return end
  if not colours then findColours() end
  box(l.tab, colours.back, colours.edge)
  Draw.text(l.tab.x0 + 8 * l.k // 1, l.tab.y0 + 4 * l.k // 1, "SLOP", colours.text, l.font)
  if l.panel then draw(l) end
end)
