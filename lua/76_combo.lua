-- The combo counter: the player's kills in quick succession count up, and at certain numbers of them a word in the title's metal slams
-- onto the top third of the battle view: DOUBLE KILL up to TOTAL SLOPIFICATION. Under it are the count and a bar of the time left.
--
-- The pictures are data/slop/*.pic (tools/make_combo.py says how they are made up). They have colours of their own, which are matched to
-- the game's here, so none of the game's is in them. Everything is drawn in the battle layer: under all panels.
if not (Client.file and Image and Image.pixels) then return end

local N = Slopify
local WORDS = 7
-- The kills for each word, at level 0 and at 100. After the last word it comes again and again, `MORE` kills apart.
local AT0, AT100, MORE = {2, 3, 5, 8, 12, 18, 26}, {2, 3, 4, 5, 7, 9, 12}, {12, 6}
local SLAM = {14, 11, 9}                    -- the sizes of the first ticks, in eighths; then it is 8
local STAYS, LEAVES = 50, 6                 -- ticks that a word is there, and of these the last, in which it closes
local GLYPH, GLYPH_HEIGHT = 40, 64          -- of combo_digits.pic
-- The triple kill has more: a shout (data/sounds/slop_triple.wav, a recording), and its words under the count, each as it is said
-- (data/slop/combo_triple.pic; PHRASE in tools/make_combo.py is what they say).
local TRIPLE, TRIPLE_TINT = 2, 4            -- its word, and what its phrase is tinted
local SHOUT_AFTER = 5                       -- ticks from the word's slam to both
-- These belong to the recording, in ticks (30 a second) from its start: when each word is said, when its last cry begins, and its end.
local SAID, CRY, SHOUT_LASTS = {0, 25, 44, 49}, 91, 138
local MEANWHILE = .4                        -- how loud the words' own sounds are under the shout
local CLEAR = 1                             -- the palette index of clear pixels

local function clamped(v, most) return math.max(0, math.min(most, v)) end

-- ---- colours, matched in the match's first seconds

local function read(name)
  local text = Client.file("slop/" .. name .. ".pic")
  if text and text:sub(1, 8) == "SLOPPIC1" then return text, string.unpack("<I2I2", text, 9) end
end

-- The palette from dark to light, for a search that ends early.
local palette = {}
for i = 0, 255 do
  if i ~= CLEAR then
    local r, g, b = N.paletteColour(i)
    palette[#palette + 1] = {i = i, r = r, g = g, b = b, sum = r + g + b}
  end
end
table.sort(palette, function(a, b)
  if a.sum ~= b.sum then return a.sum < b.sum end
  return a.i < b.i
end)
local function nearest(r, g, b)
  local sum, low, high = r + g + b, 1, #palette
  while low < high do
    local middle = (low + high) // 2
    if palette[middle].sum < sum then low = middle + 1 else high = middle end
  end
  local found, least = 0, 99
  for way = -1, 1, 2 do
    local k = way < 0 and low - 1 or low
    local p = palette[k]
    -- a colour whose sum is off by s is at least s / sqrt(3) away
    while p and (p.sum - sum) ^ 2 < 3 * least do
      local dr, dg, db = r - p.r, g - p.g, b - p.b
      local d = dr * dr + dg * dg + db * db
      if d < least then found, least = p.i, d end
      k = k + way
      p = palette[k]
    end
  end
  return found
end

-- What each word's faces are tinted: from cream over gold to red heat, and the title in its own cream.
local TINTS = {{1, 1, 1}, {1, .96, .82}, {1, .9, .58}, {1, .8, .36}, {1, .62, .25}, {1, .42, .2}}
local DITHER = {[0] = -.02, .007, .02, -.007}
local tables = {}                           -- [tint] = what turns a file's pixels into the palette's, plain and shining
local sample = read("combo_digits")
if not sample then return end

-- Matches a few of the colours; true when all are done.
local AT_ONCE = 6
local matched = 0
local function match()
  if not sample then return true end
  for _ = 1, AT_ONCE do
    local tint, i = matched // 63 + 1, matched % 63
    local c = TINTS[tint]
    if i == 0 then tables[tint] = {{["\0"] = string.char(CLEAR)}, {["\0"] = string.char(CLEAR)}} end
    local r, g, b = sample:byte(13 + 3 * i, 15 + 3 * i)
    r, g, b = r / 255, g / 255, b / 255
    -- the faces are the bright ones; the steel stays as it is
    local face = clamped((math.max(r, g, b) - .2) * 4, 1)
    r, g, b = r * (1 + (c[1] - 1) * face), g * (1 + (c[2] - 1) * face), b * (1 + (c[3] - 1) * face)
    local s = .75 * face
    local r2, g2, b2 = r + (1.05 - r) * s + .1, g + (1.05 - g) * s + .1, b + (1.05 - b) * s + .15
    for phase = 0, 3 do
      local key, d = string.char(1 + 4 * i + phase), DITHER[phase]
      tables[tint][1][key] = string.char(nearest(r + d, g + d, b + d))
      tables[tint][2][key] = string.char(nearest(r2 + d, g2 + d, b2 + d))
    end
    matched = matched + 1
    if matched == 63 * #TINTS then
      tables[WORDS] = tables[1]
      sample, palette = nil, nil
      return true
    end
  end
end
local black, white = nearest(0, 0, 0), nearest(1, 1, 1)
local cold, warm, hot = nearest(.45, .9, .3), nearest(1, .75, .15), nearest(1, .2, .1)

-- ---- pictures

-- What picks the columns of one `eighths` / 8 as wide, eight at a time: whole ones are left out or doubled, so that pixels stay hard.
local function columns(eighths)
  local into = {}
  for i = 0, eighths - 1 do into[i + 1] = "%" .. (i * 8 // eighths + 1) end
  return table.concat(into)
end

local ready = {}                            -- [name] = {scale, w, h, images: plain, shining and those of the slam}
local function free(name)
  local p = ready[name]
  if not p then return end
  for _, image in pairs(p.images) do Image.free(image) end
  ready[name] = nil
end

-- Makes the pictures of a word, or of the digits, some rows in each call: about `most` pixels. True when all are there.
local STEP, HURRY = 4000, 50000
local function make(name, tint, scale, slam, most)
  local p = ready[name]
  if p and p.scale ~= scale then
    free(name)
    p = nil
  end
  if not p then
    local text, w, h = read(name)
    p = {scale = scale, images = {}, failed = not text, fw = w, fh = h, plain = {}, rows = {}}
    ready[name] = p
    if text then
      p.text = text:sub(202, 201 + w * h)
      p.w, p.h = w * scale // 8, h * scale // 8
      -- where each word of a phrase begins
      p.starts = {}
      for i = 1, text:byte(202 + w * h) or 0 do p.starts[i] = string.unpack("<I2", text, 201 + w * h + 2 * i) * scale // 8 end
    end
    return false
  end
  if p.done then return true end
  if p.failed then return false end
  -- the plain one, the shining one, and those of the slam
  local n, w = #p.images + 1, p.fw
  local eighths = n <= 2 and scale or scale * SLAM[n - 2] // 8
  local colours, into, rows, high = tables[tint][n == 2 and 2 or 1], columns(eighths), p.rows, p.fh * eighths // 8
  while #rows < high and most > 0 do
    local y = #rows
    local from = y * 8 // eighths
    if y > 0 and from == (y - 1) * 8 // eighths then
      rows[y + 1] = rows[y]
    else
      local row = n ~= 2 and p.plain[from]
      if not row then
        row = p.text:sub(from * w + 1, (from + 1) * w):gsub(".", colours)
        most = most - w
        if n ~= 2 then p.plain[from] = row end
      end
      if eighths ~= 8 then
        row = row:gsub("(.)(.)(.)(.)(.)(.)(.)(.)", into)
        most = most - w * 3 // 2                 -- the dearer of the two
      end
      rows[y + 1] = row
    end
  end
  if #rows < high then return false end
  p.images[n] = Image.pixels(w * eighths // 8, high, table.concat(rows), CLEAR)
  p.rows = {}
  if not p.images[n] then p.failed = true end
  if n == (slam and #SLAM + 2 or 2) then p.done, p.text, p.plain, p.rows = true, nil, nil, nil end
  return false
end

-- ---- the count

local count, last, best = 0, -1000, 0       -- kills, the tick of the last one, and the word shown for it
local word, slammed                         -- the word on the screen, and its tick
local waiting                               -- the word that is to come as soon as its pictures are ready
local bumped = -1000
local shoutAt, shouted                      -- the tick when the shout begins or began, and whether it did
local tall                                  -- the view's height
local scale = 8                             -- of the pictures, in eighths

-- The scale for a view so high.
local function want(high) return high < 560 and 5 or high < 1250 and 8 or high < 1800 and 12 or 16 end
local allMade = false     -- whether there is nothing left to do but to wait for kills

local function window() return math.floor(Slop(105, 165)) end

local function between(at0, at100) return math.floor(at0 + (at100 - at0) * clamped(N.power, 1) + .5) end

-- The number of the word for a count: past the last one it goes on counting.
local function wordFor(n)
  local top = between(AT0[WORDS], AT100[WORDS])
  if n >= top then return WORDS + (n - top) // between(MORE[1], MORE[2]) end
  local found = 0
  for i = 1, WORDS - 1 do
    if n >= between(AT0[i], AT100[i]) then found = i end
  end
  return found
end

N.on("frame", "combo", function()
  local tick = N.tick
  if tick < last then count, word, waiting, last, bumped, best, shoutAt = 0, nil, nil, -1000, -1000, 0, nil end
  if count > 0 and tick - last > window() then count, best, waiting = 0, 0, nil end
  local more = 0
  for _, d in ipairs(N.deaths()) do
    if d.byMe then more = more + 1 end
  end
  if shoutAt and tick >= shoutAt then
    if not shouted then N.sound("sounds/slop_triple.wav", 1) end
    shouted = true
    if tick >= shoutAt + SHOUT_LASTS then shoutAt = nil end
  end
  if more == 0 then return end
  count, last, bumped = count + more, tick, tick
  local w = wordFor(count)
  if w > best then best, waiting = w, w end
end)

-- The digits, then the word that waits, else those that may come: some of the work in each frame, more when one waits. All words are kept
-- once they are made, but at the largest scales, where they are too many pixels: there only the next one is.
local KEPT = 12
N.on("build2", "combo", function()
  if not tall or allMade and not waiting and want(tall) == scale or not match() then return end
  if want(tall) ~= scale then scale, word, allMade = want(tall), nil, false end
  if not make("combo_digits", 1, scale, false, count > 1 and HURRY or STEP) then return end
  local w = waiting and math.min(WORDS, waiting)
  -- the phrase of the triple kill as soon as its word is there
  local two = ready["combo_" .. TRIPLE]
  if two and two.done and two.scale == scale and (not waiting or waiting == TRIPLE) then
    local p = ready.combo_triple
    if not (p and p.failed) and not make("combo_triple", TRIPLE_TINT, scale, false, waiting and HURRY or STEP) then return end
  end
  if not w then
    w = math.min(WORDS, best + 1)
    if scale <= KEPT then
      for _ = 2, WORDS do
        local p = ready["combo_" .. w]
        if not (p and p.scale == scale and (p.done or p.failed)) then break end
        w = w % WORDS + 1
      end
    end
  end
  if not make("combo_" .. w, w, scale, true, waiting and HURRY or STEP) then return end
  if not waiting then
    allMade = scale <= KEPT
    return
  end
  word, slammed, waiting = w, N.tick, nil
  -- one shout at a time: it is never cut, and a triple during it has none of its own
  if w == TRIPLE and not shoutAt then shoutAt, shouted = N.tick + SHOUT_AFTER, false end
  N.sound("sounds/slop_combo" .. w .. ".wav", clamped(Slop(.5, .8), 1) * (shoutAt and MEANWHILE or 1))
  for i = 1, WORDS do
    if i ~= w and scale > KEPT then free("combo_" .. i) end
  end
end)

-- ---- drawing

local x0, y0, x1, y1 = 0, 0, 0, 0           -- the battle view

-- Draws a part of a picture that lies at (x, y).
local function part(image, x, y, left, top, right, bottom)
  left, top, right, bottom = math.max(left, x0), math.max(top, y0), math.min(right, x1), math.min(bottom, y1)
  if right > left and bottom > top then
    Draw.clip(left, top, right, bottom)
    Draw.image(image, x, y)
  end
end

-- Draws a word in slices, each as far down as a wave says: at a high level the words wobble. Only those from `from` to `to`.
local function wavy(image, x, y, w, high, tick, from, to)
  if high < 1 then
    Draw.image(image, x, y)
    return
  end
  local slice = 2 * scale
  for at = math.max(0, from // slice * slice), math.min(w, to) - 1, slice do
    part(image, x, y + math.floor(high * math.sin(at * .28 / scale - tick * .35) + .5), x + at, y0, math.min(x + w, x + at + slice), y1)
  end
  Draw.clip()
end

-- A strip of light that leans, over a word's letters: the shining picture, seen through a gap that is further left in each few rows.
local function glint(image, x, y, w, h, at, wide)
  local band = scale // 2 + 2
  for row = 0, h - 1, band do
    local left = x + at - row * 5 // 12
    part(image, x, y, math.max(x, left), y + row, math.min(x + w, left + wide), y + math.min(h, row + band))
  end
  Draw.clip()
end

-- The middle of a word, as a part of the view's height: lower at a high level, where the view shakes more.
local function place() return Slop(.17, .21) end

-- How far a word goes with the view that the mod's shaders shake, in whole pixels.
local function shaken(x, y)
  local dx, dy = N.shaken(x, y)
  return math.floor(dx + .5), math.floor(dy + .5)
end

local function star(x, y, reach)
  local inner = reach // 4
  Draw.fill(x - reach, y, x + reach + 1, y + 1, white)
  Draw.fill(x, y - reach, x + 1, y + reach + 1, white)
  Draw.fill(x - reach // 2, y - 1, x + reach // 2 + 1, y + 2, white)
  Draw.fill(x - 1, y - reach // 2, x + 2, y + reach // 2 + 1, white)
  Draw.fill(x - inner, y - inner, x + inner + 1, y + inner + 1, white)
end

-- The word's pictures, its age, its middle, and where it is once it has slammed. Nothing: none is shown.
local function wordAt(tick)
  local age = tick - slammed
  local p = ready["combo_" .. word]
  if age < 0 or age >= STAYS or not (p and p.done) then return end
  local w, h, size = p.w, p.h, scale / 8
  local middle, centre = (x0 + x1) // 2, y0 + math.floor(math.max(tall * place(), h / 2 + 4))
  if N.inside then
    -- a spasm of the view mustn't throw the word out of it
    local up, high = centre - (y0 + y1) / 2, h / 2 + 8 * size
    local dx, dy = N.inside(-w / 2 - 4, up - high, w / 2 + 4, up + high)
    middle, centre = middle + math.floor(dx + .5), centre + math.floor(dy + .5)
  end
  local x, y, since = middle - w // 2, centre - h // 2, age - #SLAM
  if since > 0 and since < 14 and STAYS - age > LEAVES then
    -- it goes on rattling
    local by = math.max(0, Slop(-1, 7)) * (1 - since / 14)
    x, y = x + math.floor((N.noise(tick, 401) - .5) * 2 * by + .5), y + math.floor((N.noise(tick, 402) - .5) * 2 * by + .5)
  end
  return p, age, middle, centre, x, y
end

-- The hard little star on the corner of the last letter, as on the title: its place and how strong it is.
local function starAt(p, age, x, y)
  local power, size = 1 - (age - #SLAM) / 22, scale / 8
  if age <= #SLAM or STAYS - age <= LEAVES or power <= 0 then return end
  return x + p.w - math.floor((word == WORDS and 76 or 56) * size), y + math.floor((word == WORDS and 42 or 16) * size), power
end

-- What a word does to the view: asked before the word is drawn, as the frame's flares are handed over by then.
local knocked                               -- the slam that has shaken the view
local function wordHits(tick)
  local p, age, _, _, x, y = wordAt(tick)
  if not p or age < #SLAM then return end
  if knocked ~= slammed then
    -- a spasm of the view, in 60_shake.lua, which sees to it that there aren't too many
    knocked = slammed
    if N.knock then N.knock((2 + word) * Slop(.6, 2.6)) end
  end
  -- a flare that peeps over the star: btm shows none behind what is drawn here
  local fx, fy, power = starAt(p, age, x, y)
  if fx then
    N.flare(fx + 6, fy - math.floor(24 * scale / 8) - 5, Slop(210, 380) * (.7 + .09 * word), (1.5 + .3 * word) * power, .8, .9, 1)
  end
end

local function drawWord(tick)
  local p, age, middle, centre, x, y = wordAt(tick)
  if not p then return end
  local w, h, size = p.w, p.h, scale / 8
  local dx, dy = shaken(middle, centre)
  middle, centre, x, y = middle + dx, centre + dy, x + dx, y + dy
  if age < #SLAM then
    local k = SLAM[age + 1]
    Draw.image(p.images[age + 3], middle - w * k // 16, centre - h * k // 16)
    return
  end
  local since = age - #SLAM
  if since == 0 then
    -- it hits: the whole word shines for a tick
    Draw.image(p.images[2], x, y)
    return
  end
  local left = STAYS - age
  if left <= LEAVES then
    local half = h * left // (2 * LEAVES + 2)
    part(p.images[2], x, y, x, centre - half, x + w, centre + half)
    Draw.clip()
    return
  end
  if N.power > .6 and since < 8 then
    -- and leaves echoes of itself above and below
    local off = math.floor((8 - since) * 5 * size)
    Draw.image(p.images[1], x, y - off)
    Draw.image(p.images[1], x, y + off)
  end
  local high = Slop(-6, 7) * size
  wavy(p.images[1], x, y, w, high, tick, 0, w)
  -- the light runs over it once at level 0, and again and again at 100
  local times, long = 1 + math.floor(Slop(0, 3.2)), 15 - math.floor(Slop(0, 6))
  local run = since - 2
  if run >= 0 and run < times * long then
    local at, wide = math.floor(run % long / long * (w + h * 5 // 12 + 40 * size)), math.floor((14 + 3 * word) * size)
    if high < 1 then
      glint(p.images[2], x, y, w, h, at, wide)
      glint(p.images[2], x, y, w, h, at - math.floor(16 * size), math.floor(5 * size))
    else
      wavy(p.images[2], x, y, w, high, tick, at, at + wide)
    end
  end
  local fx, fy, power = starAt(p, age, x, y)
  if fx then star(fx, fy, math.floor((9 + 3 * word) * size * power) + 1) end
end

local function drawCount(tick)
  local p = ready.combo_digits
  if count < 2 or not (p and p.done) then return end
  local size = scale / 8
  local wide, high, step = GLYPH * scale // 8, GLYPH_HEIGHT * scale // 8, math.floor(30 * size)
  local text = "x" .. math.min(count, 9999)
  local since = tick - bumped
  local jump = since < 4 and math.floor((4 - since) * Slop(2, 6) * size) or 0
  local middle = (x0 + x1) // 2
  local y = y0 + math.floor(math.max(tall * place(), 59 * size) + (best >= WORDS and 84 or 52) * size)
  local dx, dy = shaken(middle, y + high // 2)
  middle, y = middle + dx, y + dy
  local x = middle - step * #text // 2
  local wobble = math.max(0, Slop(-5, 6) * size)
  for i = 1, #text do
    local glyph = i == 1 and 10 or text:byte(i) - 48
    local gx, gy = x + (i - 1) * step - (wide - step) // 2, y - jump + math.floor(wobble * math.sin(tick * .4 + i * 1.1) + .5)
    part(p.images[since < 2 and 2 or 1], gx - glyph * wide, gy, gx, gy, gx + wide, gy + high)
  end
  Draw.clip()
  -- the time left
  local rest = clamped(1 - (tick - last) / window(), 1)
  local half, thick = math.floor(70 * size), math.max(4, math.floor(6 * size))
  local bx, by = middle - half, y + high - math.floor(2 * size)
  Draw.fill(bx - 2, by - 2, bx + 2 * half + 2, by + thick + 2, black)
  local long = math.floor(2 * half * rest + .5)
  if long > 0 then
    Draw.fill(bx, by, bx + long, by + thick, rest > .5 and cold or rest > .22 and warm or hot)
    Draw.fill(bx, by, bx + long, by + 1, white)
  end
end

-- The triple kill's phrase, under the bar and clear of any combo word: each of its words bounces in as it is said, and all of them shine
-- and bounce at the last cry. They are there for as long as the shout is.
local function drawPhrase(tick)
  local p, age = ready.combo_triple, tick - shoutAt
  if age < 0 or age >= SHOUT_LASTS or not (p and p.done) then return end
  local size = scale / 8
  local top = y0 + math.floor(math.max(tall * place(), 59 * size) + (best >= WORDS and 162 or 130) * size)
  local x, half, left = (x0 + x1) // 2 - p.w // 2, p.h, SHOUT_LASTS - age
  if left <= LEAVES then half = p.h * left // (2 * LEAVES + 2) end
  local dx, dy = shaken((x0 + x1) // 2, top + p.h // 2)
  x, top = x + dx, top + dy
  local high = math.max(0, Slop(-2, 6)) * size
  for i = 1, #p.starts do
    local since = age - (age >= CRY and CRY or SAID[i] or SAID[#SAID])
    if since >= 0 then
      -- it never rises over the bar: a bounce goes down and back
      local bounce = since < 15 and math.abs(math.cos(since * math.pi / 6)) * (1 - since / 15) * Slop(18, 34) * size or 0
      local y = top + math.floor(bounce + high * (1 + math.sin(i * 1.3 - tick * .35)) + .5)
      part(p.images[since < 2 and 2 or 1], x, y, x + p.starts[i], y + p.h // 2 - half, x + (p.starts[i + 1] or p.w), y + (p.h + 1) // 2 + half)
    end
  end
  Draw.clip()
end

local function measure()
  tall = N.height
  x0, y0 = math.floor(N.left), math.floor(N.top)
  x1, y1 = x0 + math.floor(N.width), y0 + math.floor(tall)
end

N.on("draw", "combo", function()
  measure()
  if word then wordHits(N.tick) end
end)

N.on("over", "combo", function()
  measure()
  drawCount(N.tick)
  if word then drawWord(N.tick) end
  if shoutAt then drawPhrase(N.tick) end
end)
