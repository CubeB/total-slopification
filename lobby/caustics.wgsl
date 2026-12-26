const R_shore: i32 = 0;
const R_noise: i32 = 1;
const R_surface: i32 = 2;
const R_web: i32 = 3;
const R_relief: i32 = 4;
const R_cast: i32 = 5;
const R_reach: i32 = 6;
const R_floor: i32 = 7;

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

// Shapes are the parts of the view that have water or its coast, which are the last values of what is sent: `part()` of what is drawn on, which has
// room for more, by how fine the step is to be in this frame. `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let area = btm_data(btm_count() - btm_shapes() + shape);
    return BtmCorner((area.xy + (side(corner) * 0.5 + 0.5) * area.zw) * part(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part()); }

fn part() -> f32 { return 1.0 / waves_wide(); }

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

fn noise(p: vec2<f32>) -> vec4<f32> { return btm_picture(R_noise, p * 256.0); }

// How many pixels of the map a texel of the shore's picture is, and how many there are.
const SHORE = 2048.0;
fn shore_step() -> f32 {
    let m = btm_map_size();
    for (var s = 4.0; s < 16.0; s *= 2.0) {
        if (max(m.x, m.y) / s <= SHORE && floor(m.x / s) * floor(m.y / s) <= 6000000.0) { return s; }
    }
    return 16.0;
}

// The same for a texel of the open water's, and of the colours of beach and sea.
const OPEN = 512.0;
fn open_step() -> f32 { let m = btm_map_size(); return 32.0 * ceil(max(m.x, m.y) / 32.0 / OPEN); }
const TONES = 512.0;
fn tone_step() -> f32 { let m = btm_map_size(); return 16.0 * ceil(max(m.x, m.y) / 16.0 / TONES); }

// How far a place of the map's picture is from the shore, above 0 in the water, and how deep the water is there.
fn shore(m: vec2<f32>) -> vec2<f32> {
    let size = btm_map_size();
    if (any(m < vec2<f32>(0.0)) || any(m >= size)) { return vec2<f32>(-999.0); }
    let step = shore_step();
    let s = btm_picture(R_shore, clamp(m / step, vec2<f32>(0.5), floor(size / step) - 0.5));
    // its last number is 1 when it is ready
    return select(s.rg, vec2<f32>(-999.0), s.b < 0.999);
}

// How far a place is out on the deep sea, 0 in the shallows and 1 over the deep.
fn far_out(s: vec2<f32>) -> f32 {
    return smoothstep(0.22, 0.85, clamp(s.x / 230.0, 0.0, 1.0) * 0.72 + clamp(s.y / 75.0, 0.0, 1.0) * 0.28);
}

// The distance and depth, the depth away from the shore taken from a little to the side, so that no edge of the heights' grid shows.
fn soft_shore(m: vec2<f32>, s: vec2<f32>) -> vec2<f32> {
    if (s.x < 12.0) { return s; }
    let to = (noise(m / 420.0).zw - 0.5) * 170.0 + (noise(m / 120.0).xy - 0.5) * 60.0;
    let there = shore(m + to * smoothstep(12.0, 70.0, s.x));
    return vec2<f32>(s.x, mix(s.y, max(there.y, 0.0), smoothstep(12.0, 50.0, s.x)));
}
const RUN_UP = 7.0;

fn water_at(at: vec2<f32>) -> vec2<f32> {
    let w = btm_picture(R_surface, on_grid(at));
    return vec2<f32>(w.r, max(w.g, w.a));
}

// The slope of the water's surface at a place, `wet` of it.
fn slope_at(at: vec2<f32>, wet: f32) -> vec2<f32> {
    if (wet <= 0.0) { return vec2<f32>(0.0); }
    return 0.5 * vec2<f32>(
        water_at(at + vec2<f32>(1.0, 0.0)).x - water_at(at - vec2<f32>(1.0, 0.0)).x,
        water_at(at + vec2<f32>(0.0, 1.0)).x - water_at(at - vec2<f32>(0.0, 1.0)).x) * wet;
}

// The tile of the web at a place in it, each cell of the 24 by 24 being 1.
fn web_at(p: vec2<f32>) -> vec4<f32> {
    let wide = web_wide();
    if (wide >= 768.0) { return btm_picture(R_web, p * 32.0); }
    let q = p * wide / 24.0;
    return btm_picture(R_web, q - floor(q / wide) * wide + 1.0);
}

// How many cells of the ground a texel of its picture is: one, or some in a very large map.
const RELIEF = 1024.0;
fn relief_cells() -> f32 { let s = btm_map_size() / 16.0; return ceil(max(s.x, s.y) / RELIEF); }

// The ground's height, the mean of those around, and the sun past the hills.
fn relief(xz: vec2<f32>) -> vec3<f32> {
    let n = relief_cells();
    let size = floor(btm_map_size() / 16.0 / n);
    return btm_picture(R_relief, clamp((xz + btm_view.camera) / 16.0 / n + 0.5, vec2<f32>(0.5), size - 0.5)).rgb;
}

// The field of what casts shadows, over the map from the view's corner on: a texel is two pixels, or more in a very large view.
const CAST = vec2<f32>(1536.0, 1024.0);
const BEYOND = 256.0;
fn cast_texel() -> f32 {
    let s = (btm_view.size + vec2<f32>(0.0, BEYOND)) / CAST;
    return max(2.0, 2.0 * ceil(max(s.x, s.y) / 2.0));
}
// Two heights in a byte each, for blocks of the view: the highest of what stands there and of what flies, no lower than they are.
const HIGH = 1020.0;
fn as_top(h: f32) -> f32 { return ceil(clamp(h, 0.0, HIGH) / 4.0) / 255.0; }
fn tops_of(c: vec4<f32>) -> vec2<f32> { return round(c.gb * 255.0) * 4.0; }
fn cast_reach() -> vec2<f32> { return btm_view.size + vec2<f32>(0.0, BEYOND); }

// The models that cast shadows: whether one stands at a place and its top, and whether one flies there and its top, each times how much of
// the place it covers. `r` is how wide the place is, in pixels.
fn cast_at(xz: vec2<f32>, r: f32) -> vec4<f32> {
    let t = cast_texel();
    return btm_picture_level(R_cast, xz / t, log2(max(r * 2.0 / t, 1.0)));
}

// How thick what flies is taken to be, in pixels: only its upper side is seen.
const FLYER = 6.0;

// How much of the way at `t` from a place is hidden by what flies: a thin plate at its top. It is apart from what stands, or a plane
// over a tank would be joined to it by a wall. A step may go past the plate: it is looked for as wide as the step is, and then read
// where the way meets it.
fn plate(from_: vec3<f32>, way: vec3<f32>, t: f32, step: f32, before: f32, wide: f32) -> f32 {
    let q = from_ + way * t;
    let near = cast_at(q.xz, max(max((t + before) * wide, 1.0), step));
    if (near.b <= 0.01) { return 0.0; }
    // of two at different heights the mean is neither's: no further off than the next step
    let t2 = clamp((near.a / near.b - 1.0 - from_.y) / way.y, max(t - step, 1.0), t + step);
    let r = max((t2 + before) * wide, 1.0);
    let p = from_ + way * t2;
    let f = cast_at(p.xz, r);
    if (f.b <= 0.01) { return 0.0; }
    // only one over the place: what flies doesn't shade its own upper side
    let over = smoothstep(3.0, 8.0, f.a / f.b - from_.y);
    return f.b * over * (1.0 - smoothstep(FLYER, FLYER * 2.0 + r, abs(f.a / f.b - p.y)));
}

// Whether nothing at all stands or flies within 32 pixels of a place: a texel of the field's last level is 32 of the first's each way, and
// of the four around the place each has a share. A thing of one texel alone is a thousandth of one, which these numbers still hold.
fn empty_at(xz: vec2<f32>) -> bool {
    let c = btm_picture_level(R_cast, xz / cast_texel(), 5.0);
    return c.r + c.b <= 0.0;
}

// How much of a light beyond is hidden from a place by the models, 0 to 1. `way` is the way to it, 1 long across the map; `far` how
// far to look; `wide` how fast the light's cone widens. Things are read as wide as the cone is there, so an edge near by is hard and
// one far off is soft. `before` is how far the light still goes after the place. `tops` is the highest of what stands around there and of
// what flies: past these nothing is looked for.
fn hidden(from_: vec3<f32>, way: vec3<f32>, far: f32, wide: f32, steps: i32, before: f32, tops: vec2<f32>) -> f32 {
    var most = 0.0;
    var t = 1.6;
    let size = cast_reach();
    let longer = work().x;
    let low = lowest_flying();
    // up to where the way is known to be empty, and where to look next. The steps are the same, but nothing is read there.
    var clear = 0.0;
    var look = 0.0;
    for (var i = 0; i < steps; i++) {
        if (t > far) { break; }
        let q = from_ + way * t;
        let past = vec2<f32>(q.y - 4.0 - t * 0.15) > tops;
        if (all(past) || most > 0.985 || any(q.xz < vec2<f32>(0.0)) || any(q.xz > size)) { break; }
        let r = max((t + before) * wide, 1.0);
        let step = max(1.7, t * 0.1 * longer);
        if (t >= look && r < 8.0) {
            look = t + 16.0;
            if (empty_at(from_.xz + way.xz * look)) {
                clear = t + 32.0;
                look = clear;
            }
        }
        // (what flies is looked for as far as the next step)
        if (r < 8.0 && t + select(step, 0.0, past.y) < clear) {
            t += step;
            continue;
        }
        // what stands is there from its top down
        if (!past.x) {
            let c = cast_at(q.xz, r);
            let edge = 0.8 + max(t * wide, 1.0);
            if (c.r > 0.01) { most = max(most, c.r * smoothstep(0.6, 0.6 + edge, c.g / c.r - q.y)); }
        }
        // and what flies only about its height
        if (!past.y && q.y + step * way.y + FLYER * 2.0 + r > low) { most = max(most, plate(from_, way, t, step, before, wide)); }
        t += step;
    }
    return most;
}

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

// How dark the bed of the sea is by what floats, flies and dives over it, for the pixel that shows it. The light is followed from the
// bed to the surface, and on from there. It is so for all pixels, those of a hull and of the beach too: the waves show the bed from beside.

// The way to the sun under water, 1 long across the map: the light is bent down where it comes in, by a third.
const SUNK = vec3<f32>(-0.9545, 1.811, 0.2983);

fn dark_at(at: vec2<f32>) -> f32 {
    let sea = btm_view.sea;
    // the hills' shade on the water
    let sun = mix(1.0, relief(vec2<f32>(at.x, at.y + sea * 0.5)).z, 0.6);
    let near_by = btm_picture_pixel(R_reach, vec2<i32>(at) / 16);
    if (near_by.r == 0.0) { return 1.0 - sun; }
    let h = btm_picture(R_floor, at).z;
    if (h > sea + 12.0) { return 0.0; }
    let deep = max(sea - h, 0.0);
    let from_ = vec3<f32>(at.x, min(h, sea), at.y + h * 0.5);
    let soft = 0.018 * shadow().y;
    let far = deep / SUNK.y;
    var most = 0.0;
    // what is under water: from the bed up
    var t = 2.0;
    for (var i = 0; i < 16; i++) {
        if (t > far || most > 0.985) { break; }
        let step = max(2.2, t * 0.12 * work().x);
        most = max(most, plate(from_, SUNK, t, step, 0.0, soft * 2.5));
        t += step;
    }
    // and what is over it. The water scatters the light, so an edge is softer the deeper the bed is.
    let top = from_ + SUNK * far;
    most = max(most, hidden(vec3<f32>(top.x, sea, top.z), SUN / length(SUN.xz), 420.0, soft, 40, far * 1.1, tops_of(near_by)));
    let c = cast_at(top.xz, 6.0628663);
    let near = 0.35 * c.r * (1.0 - smoothstep(0.0, 24.0, deep));
    // light comes in from all around under water: less is missing where it is deep, and never none
    let left = mix(0.66, 1.0, exp(-deep / 60.0));
    return 1.0 - sun * (1.0 - most * left) * (1.0 - near);
}

// The light of the caustics on the bed, and how dark the bed is.

// A filament over an edge `e` pixels away: a bright thread a pixel or two wide, which is as thin as can move without a shimmer, in a
// faint halo. Red falls off first, so that the halo is of the water's colour.
fn filament(e: f32) -> vec3<f32> {
    return 0.62 * exp(-e * e * vec3<f32>(1.5, 1.15, 1.0)) + 0.17 * exp(-e * vec3<f32>(0.75, 0.52, 0.45));
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let m = map_at(at);
    let s = shore(m);
    let t = btm_view.time;
    let w = water_of();
    let rich = work().y != 0.0;
    let wet = smoothstep(-1.0, 1.5, s.x);
    let slope = slope_at(at, wet);
    // the shadows on the bed, seen through the waves: these bend them the more the deeper the bed is
    var dark = 0.0;
    if (shadow().z != 0.0) {
        let ripple = sin(m.yx * vec2<f32>(0.21, 0.17) + t * vec2<f32>(1.3, 1.1)) + 0.6 * sin(m.xy * vec2<f32>(0.13, 0.19) - t * vec2<f32>(0.9, 1.2));
        dark = dark_at(held_in(at + (ripple * 0.9 - slope * 5.0) * clamp(s.y / 20.0, 0.0, 1.6)));
    }
    if (s.x < -RUN_UP - 8.0) { return vec4<f32>(0.0, 0.0, 0.0, dark); }
    let here = water_at(at);
    let far = far_out(soft_shore(m, s));
    var light = vec3<f32>(0.0);
    // caustics: sharp in the shallows, wide and faint where it is deep
    if (w.caustics > 0.0 && wet > 0.0) {
        // two fine webs that drift over each other, and a larger faint one under them
        let cell = max(w.cell, 6.0);
        var sway = (noise(m / 410.0).xy - 0.5) * 30.0 + slope * 4.0;
        if (rich) { sway += (noise(m / 120.0 + t * 0.008).zy - 0.5) * 7.0; }
        let turned = vec2<f32>(0.809 * m.x - 0.588 * m.y, 0.588 * m.x + 0.809 * m.y);
        let ea = web_at((m + sway + vec2<f32>(4.0, 2.2) * t) / cell).r * cell * 0.5;
        let eb = web_at((turned - sway - vec2<f32>(2.8, -3.6) * t) / (cell * 1.31)).g * cell * 0.655;
        // each web is strong where a slow field says so, so that one gives way to the other, and a quicker one flickers
        let turn = noise(m / 340.0 + vec2<f32>(t * 0.011, -t * 0.007));
        let flicker = noise(m / 71.0 + vec2<f32>(t * 0.07, t * 0.055));
        var web = filament(ea) * smoothstep(0.18, 0.62, turn.x) * (0.45 + 1.1 * flicker.y);
        web += filament(eb) * (1.0 - smoothstep(0.30, 0.75, turn.x)) * (0.40 + 1.0 * flicker.z);
        if (rich) {
            let wide = vec2<f32>(0.914 * m.x + 0.407 * m.y, -0.407 * m.x + 0.914 * m.y);
            let ec = web_at((wide + sway * 1.6 + vec2<f32>(-1.9, 2.6) * t) / (cell * 2.6)).r * cell * 1.3;
            web += filament(ec * 0.45) * 0.22 * (0.4 + turn.z);
        }
        // Bright where the water is shallow, and next to none over the deep. Large patches that drift have less or none.
        let drift = noise(m / 830.0 + vec2<f32>(t * 0.0035, -t * 0.002)).x * 0.6 + noise(m / 370.0 + vec2<f32>(-t * 0.005, t * 0.004)).w * 0.4;
        let patches = 0.10 + 1.15 * smoothstep(0.38, 0.60, drift);
        let amount = web * w.caustics * patches * mix(0.95, 0.05, far) * smoothstep(0.0, 5.0, s.x) * wet * (1.0 - 0.92 * smoothstep(0.05, 0.6, dark));
        // held as it grows: more of it fills the web in and doesn't whiten it
        light = amount / (1.0 + 0.45 * amount);
        // the deep has a slow swell in place of the web: broad bands, lighter and darker, that bend and fade
        let v = noise(m / 1300.0 + t * 0.002).xy - 0.5;
        let a = vec2<f32>(0.86 * m.x + 0.51 * m.y, 0.86 * m.y - 0.51 * m.x) + v * 130.0;
        let b = noise(vec2<f32>(a.x / 330.0 - t * 0.018, a.y / 1150.0)).x + noise(vec2<f32>(a.x / 145.0 - t * 0.026, a.y / 560.0 + 0.4)).z * 0.55 - 0.775;
        light += vec3<f32>(0.22, 0.26, 0.30) * b * far * min(0.55 + 0.45 * w.caustics, 1.4);
    }
    // the air under foam makes the water lighter around it
    if (here.y > 0.003) { light += vec3<f32>(0.10, 0.34, 0.36) * min(here.y, 0.8) * wet; }
    return vec4<f32>(light, dark);
}
