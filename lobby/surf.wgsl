const R_shore: i32 = 0;
const R_open: i32 = 1;
const R_noise: i32 = 2;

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

fn part() -> f32 { return grid(); }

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

// The waves that roll in to the coasts: the water's height in pixels, and foam from 0 to 1 and more.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let m = map_at(at);
    let s = shore(m);
    let w = water_of();
    let reach = max(w.reach, 8.0);
    if (w.surf <= 0.0 || s.x < -RUN_UP - 4.0 || s.x > reach + 8.0) { return vec4<f32>(0.0); }
    let t = btm_view.time;
    let coarse = noise(m / 620.0);
    let fine = noise(m / 97.0 + vec2<f32>(0.0, t * 0.006));
    let open = btm_picture(R_open, clamp(m / open_step(), vec2<f32>(0.5), ceil(btm_map_size() / open_step()) - 0.5)).r;
    let power = w.surf * mix(0.12, 1.0, open);
    let d = s.x + (fine.x - 0.5) * 9.0 + (noise(m / 31.0).y - 0.5) * 2.5;
    // Waves are nearer to each other, and slower, close to the shore. A wave is a band of `q` between two whole numbers, its
    // steep front on the shore's side.
    let along = (coarse.x + coarse.y) * 2.6 + fine.z * 0.35;
    let q = 2.6 * pow(clamp(d, 0.0, reach) / reach, 0.8) + t / 4.6 + along;
    let k = floor(q);
    let f = q - k;
    let part = smoothstep(0.36, 0.60, noise(m / 390.0 + vec2<f32>(k * 0.37, k * 0.61)).z);
    let near = smoothstep(reach, reach * 0.3, d);
    let crest = smoothstep(0.0, 0.26, f) * (1.0 - smoothstep(0.26, 0.85, f));
    let on_water = smoothstep(-1.0, 3.0, d);
    let height = crest * near * (0.35 + 0.65 * part) * on_water * power * 3.6;
    let breaking = smoothstep(reach * 0.55, reach * 0.16, d + (fine.y - 0.5) * reach * 0.25) * part;
    let front = smoothstep(0.08, 0.17, f) * (1.0 - smoothstep(0.22, 0.38, f));
    let wash = smoothstep(0.14, 0.24, f) * (1.0 - smoothstep(0.3, 0.95, f));
    var foam = breaking * on_water * (front * 0.95 + wash * 0.5);
    // the wave that reaches the shore runs up it and back, and leaves lace that dissolves
    let q0 = t / 4.6 + along;
    let part0 = smoothstep(0.30, 0.60, noise(m / 390.0 + vec2<f32>(floor(q0) * 0.37, floor(q0) * 0.61)).z);
    let f0 = q0 - floor(q0);
    let run = sin(3.14159 * pow(f0, 0.55)) * (0.35 + 0.65 * part0);
    let flat_shore = 1.0 - smoothstep(6.0, 14.0, -s.y);
    let edge = -RUN_UP * run * flat_shore + 1.0;
    let line = bump(d - edge - 1.2, 1.5) * (0.35 + 0.65 * run);
    let lace = smoothstep(edge - 0.5, edge + 1.5, d) * (1.0 - smoothstep(edge + 4.0, edge + 15.0, d)) * (1.0 - f0) * 0.6;
    foam = max(foam, (line + lace) * (0.45 + 0.55 * part0));
    return vec4<f32>(height, foam * power, 0.0, 0.0);
}
