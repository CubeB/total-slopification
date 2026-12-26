const R_shape: i32 = 0;

// Places and sizes are in pixels of the world, from the view's corner. The pictures of what the view shows are finer: `fine()` of their pixels to
// one of the world's, each way, as on the screen, but no more than MOST_FINE; whole numbers are such pixels.
const TAU = 6.2831853;
const MOST_FINE = 4.0;

fn detail() -> f32 { return min(btm_view.scale, MOST_FINE); }
fn fine() -> i32 { return i32(detail()); }

fn px(at: vec2<f32>) -> vec2<i32> { return vec2<i32>(floor(at * detail())); }

fn mid(p: vec2<i32>) -> vec2<f32> { return (vec2<f32>(p) + 0.5) / detail(); }

// These pictures are as large as the view on the screen, and a part of them is drawn: a place there is this many times the world's.
fn on_view() -> f32 { return detail() / btm_view.scale; }

// The pixel of the map's picture at a place.
fn map_at(at: vec2<f32>) -> vec2<f32> { return btm_view.camera + at; }

fn held_in(at: vec2<f32>) -> vec2<f32> { return clamp(at, vec2<f32>(0.5), btm_view.size - 0.5); }

// Some pictures have the same size in every view, so that a large one doesn't take the adapter's memory: these are drawn in a part of it. How many
// of their pixels there are to one of the world's, each way: a whole number of them, or a whole number of the world's to one.
fn fit(room: vec2<f32>) -> f32 {
    let n = min(room.x / btm_view.size.x, room.y / btm_view.size.y);
    return select(1.0 / ceil(1.0 / n), floor(n), n >= 1.0);
}
// For the water's height and waves and for what bends the picture: one to one, but in a view of more than 2048 by 1152.
fn grid() -> f32 { return min(fit(vec2<f32>(2048.0, 1152.0)), 1.0); }
fn on_grid(at: vec2<f32>) -> vec2<f32> { return clamp(at * grid(), vec2<f32>(0.5), btm_view.size * grid() - 0.5); }
// The most for light and shade, and for the marks: as fine as the view's pictures.
fn finest() -> f32 { return min(fit(vec2<f32>(3840.0, 2160.0)), detail()); }

// The corners of a rectangle's two triangles, from -1 to 1.
fn side(i: i32) -> vec2<f32> {
    let k = array<i32, 6>(0, 1, 2, 2, 1, 3)[i % 6];
    return vec2<f32>(f32(k & 1), f32(k >> 1u)) * 2.0 - 1.0;
}

const NOWHERE = vec2<f32>(4.0e6, 4.0e6);

fn top_of(c: vec3<f32>) -> f32 { return max(c.r, max(c.g, c.b)); }

fn luma(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.299, 0.587, 0.114)); }

fn bump(x: f32, w: f32) -> f32 { return exp(-x * x / (w * w)); }

// Under the gray of the fog of war an effect is faint and gray.
fn dimmed(c: vec3<f32>, seen: u32) -> vec3<f32> {
    if (seen == 1u) { return mix(c, vec3<f32>(luma(c)), 0.8) * 0.25; }
    return c;
}

fn part() -> f32 { return on_view(); }

fn extent() -> vec2<f32> { return btm_view.size + 8.0; }

// What the script asks for in this frame, alike for all steps (lua/04_shaders.lua, `params`).
struct Water { caustics: f32, cell: f32, surf: f32, reach: f32 }
fn water_of() -> Water { let v = btm_data(0); return Water(v.x, v.y, v.z, v.w); }
// how much of the coast is drawn as clear shallows
fn shallows() -> f32 { return btm_data(1).x; }
fn water_drawn() -> bool { return btm_data(1).y != 0.0; }
fn has_map() -> bool { return btm_data(1).z != 0.0; }
// how low the lowest top of what flies is
fn lowest_flying() -> f32 { return btm_data(1).w; }
// strength, softness, whether the sun casts them and the lights do
fn shadow() -> vec4<f32> { return btm_data(2); }
// strength, 1 / levels, lights or not, rings or hot air or not
fn glow() -> vec4<f32> { return btm_data(3); }
// flares, whole pixels, marks, smoke
fn has() -> vec4<f32> { return btm_data(4); }
// how much longer the steps to a light are, whether the water has all of its detail, whether the view shakes (last.wgsl), how crowded with lights
fn work() -> vec4<f32> { return btm_data(5); }
fn grade() -> vec4<f32> { return btm_data(6); }
fn flash() -> vec4<f32> { return btm_data(7); }
// the ways of two winds that are blended; how much of the second, the strength, the time, whether there are gusts
fn winds() -> vec4<f32> { return btm_data(8); }
fn how_windy() -> vec4<f32> { return btm_data(9); }
// stains, wind or gusts, how crowded with rings, the beams that follow
fn also() -> vec4<f32> { return btm_data(10); }
// how many numbers of light and shade there are to a pixel of the world, each way, but no more than the picture has pixels; and how many of the
// world's pixels there are to one of the waves, each way
fn dense() -> f32 { return min(btm_data(11).x, finest()); }
// how many explosions throw light: they come after the beams
fn thrown() -> i32 { return i32(btm_data(11).z); }
fn waves_wide() -> f32 { return max(btm_data(11).y, 1.0 / grid()); }
// the side of the caustics' tile
fn web_wide() -> f32 { return btm_data(11).w; }
const BEAMS = 12;

// Whether a pixel shows a model, and not the ground or a flat picture, which faces the viewer.
fn is_model(at: vec2<f32>) -> bool {
    let k = btm_kind(at);
    if (k == BTM_UNIT || k == BTM_WRECK) { return true; }
    if (k == BTM_FEATURE || k == BTM_SHOT || k == BTM_MOD) {
        return distance(btm_normal(at), vec3<f32>(0.0, 0.8944272, 0.4472136)) > 0.012;
    }
    return false;
}

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

// What a pixel shows and how it faces, in a byte: what it is (lib/kinds.wgsl), and from 4 on the way of its normal, in eight steps each for x
// and z. A picture that is finer than the light and the shade on it finds the one of them that is like its own pixel by it (last.wgsl).
fn like(what: f32, n: vec2<f32>) -> f32 {
    let k = clamp(round((n * 0.5 + 0.5) * 7.0), vec2<f32>(0.0), vec2<f32>(7.0));
    return what + 4.0 * (k.x + 8.0 * k.y);
}

// What each pixel is to the effects, in a byte (lib/tags.wgsl), and what it shows and how it faces, in another (lib/seen.wgsl). The beams' ends are after the numbers of the frame, and after these where
// the view is in the frame and the explosions that throw light: the middle of each and how wide its disc is, as one of two kinds or the other.
fn on_beam(at: vec2<f32>) -> bool {
    for (var i = 0; i < i32(also().w); i++) {
        let b = btm_data(BEAMS + i);
        let d = b.zw - b.xy;
        let t = clamp(dot(at - b.xy, d) / max(dot(d, d), 0.01), 0.0, 1.0);
        let off = at - b.xy - d * t;
        if (dot(off, off) < 4.0) { return true; }
    }
    return false;
}

// Whether one has the wider of its two discs, which then has light well past the other one's edge. A place under smoke or an explosion tells
// nothing of it, and one that is all under them is of the wider kind.
fn is_wide(l: vec4<f32>) -> bool {
    if (l.w == 0.0) { return false; }
    var lit = 0;
    var open = 0;
    for (var i = 0; i < 8; i++) {
        let a = (f32(i) + 0.5) * TAU / 8.0;
        let q = l.xy + vec2<f32>(cos(a), 0.85 * sin(a)) * l.w * select(0.3, 0.42, (i & 1) == 0);
        let over = btm_over(q);
        let light = over == BTM_LIGHT;
        lit += i32(light);
        open += i32(light || over != BTM_SMOKE && over != BTM_FLAME && over != BTM_SPARK && btm_kind(q) != BTM_BLAST);
    }
    return lit * 2 >= open;
}

// The part of the picture that is drawn (lib/part.wgsl), and which of the lights are wide, a bit for each: the first 16 of them and the others.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    var wide = vec2<f32>(0.0);
    for (var i = 0; i < thrown(); i++) {
        if (is_wide(btm_data(BEAMS + i32(also().w) + 1 + i))) { wide[i / 16] += f32(1u << u32(i % 16)); }
    }
    let c = side(corner) * 0.5 + 0.5;
    return BtmCorner(c * extent() * part(), vec4<f32>(wide, 0.0, 0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part(), vec2<u32>(p.a.xy + 0.5)); }

// Their light at a place: the game's picture of one has 32 rows, the brightest in its middle, with grain. The rows of all added up, and how many
// times as bright they make what is there.
fn thrown_at(at: vec2<f32>, wide: vec2<u32>) -> vec2<f32> {
    let first = BEAMS + i32(also().w);
    let place = floor(at);
    var sum = 0.0;
    var times = 1.0;
    for (var i = 1; i <= thrown(); i++) {
        let l = btm_data(first + i);
        let off = floor(l.xy + 0.5) - place;
        let half = floor(select(l.z, l.w, (wide[(i - 1) / 16] >> u32((i - 1) % 16) & 1u) != 0u) * 0.5);
        if (half <= 0.0 || dot(off, off) > half * half) { continue; }
        let grain = floor(fract(sin(dot(place + l.xy, vec2<f32>(12.9898, 78.233))) * 43758.547) * 10.0);
        let row = floor(32.0 * (sqrt(off.x * off.x + 1.33 * off.y * off.y) + grain) / half);
        let bright = clamp(32.0 - row, 0.0, 31.0);
        sum += bright;
        times *= 1.0 + bright / 30.0;
    }
    return vec2<f32>(sum, times);
}

// Whether it is so white at a place that nothing that flies is seen on it: from 24 rows to 60 on, each pixel by a number of its own.
const FAINT = 24.0;
const WHITE = 60.0;
fn too_white(at: vec2<f32>, wide: vec2<u32>) -> bool {
    let sum = thrown_at(at, wide).x;
    if (sum <= FAINT) { return false; }
    let p = vec2<f32>(px(at)) + btm_data(BEAMS + i32(also().w)).xy * detail();
    let own = fract(52.98292 * fract(0.06711056 * p.x + 0.00583715 * p.y));
    return sum > FAINT + floor(own * (WHITE - FAINT));
}

// Whether the white of a picture of an explosion is on ground that their light had made white before: then it changes nothing, and gives no light.
const ALL_WHITE = 0.96;
fn on_white(at: vec2<f32>, wide: vec2<u32>) -> bool {
    let c = btm_world(at);
    if (min(c.r, min(c.g, c.b)) < ALL_WHITE || thrown() == 0) { return false; }
    let ground = btm_map_colour(map_at(at)) * thrown_at(at, wide).y;
    return min(ground.r, min(ground.g, ground.b)) >= ALL_WHITE;
}

fn step_at(at: vec2<f32>, wide: vec2<u32>) -> vec4<f32> {
    var tag = u32(btm_sight(at));
    if (tag == 0u) { return vec4<f32>(0.0, 0.0, 0.0, 1.0); }
    let kind = btm_kind(at);
    let over = btm_over(at);
    if (kind == BTM_GROUND && over == 0) { tag |= 4u; }
    let model = is_model(at);
    let s = shape_px(px(at));
    if (model) { tag |= 32u; }
    // what smoke or another's light lies over shows other colours than its own, and gives no light
    let own = over == 0 || over == BTM_FLAME || over == BTM_SPARK;
    if (own && kind == BTM_SHOT) {
        tag |= 8u;
        if (on_beam(at)) { tag |= 16u; } else if (!model) { tag |= 64u; }
    }
    if (own && kind == BTM_BLAST && !on_white(at, wide)) { tag |= 72u; }
    if (over == BTM_FLAME) { tag |= 72u; }
    if (over == BTM_SPARK) { tag |= 8u; }
    // (light that falls on what stands on the ground lies over it: where nothing does, there is none)
    let bare = (kind == BTM_GROUND || kind == BTM_FEATURE) && (over == 0 || over == BTM_SHADOW || over == BTM_FOAM);
    if (!bare && too_white(at, wide)) { tag |= 128u; }
    return vec4<f32>(f32(tag) / 255.0, like(s.w, s.xy) / 255.0, f32((tag & 8u) >> 3u), 1.0);
}
