const R_shape: i32 = 0;
const R_relief: i32 = 1;
const R_cast: i32 = 2;
const R_reach: i32 = 3;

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

// The one shape is a part of what is drawn on, which has room for more: `part()` of it each way, by how fine the step is to be in this frame.
// `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let c = side(corner) * 0.5 + 0.5;
    return BtmCorner(c * extent() * part(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part()); }

fn part() -> f32 { return dense(); }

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

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

fn normal_of(s: vec4<f32>) -> vec3<f32> { return vec3<f32>(s.x, sqrt(max(1.0 - s.x * s.x - s.y * s.y, 0.0)), s.y); }

fn point_of(at: vec2<f32>, h: f32) -> vec3<f32> { return vec3<f32>(at.x, h, at.y + h * 0.5); }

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

// What a pixel shows and how it faces, in a byte: what it is (lib/kinds.wgsl), and from 4 on the way of its normal, in eight steps each for x
// and z. A picture that is finer than the light and the shade on it finds the one of them that is like its own pixel by it (last.wgsl).
fn like(what: f32, n: vec2<f32>) -> f32 {
    let k = clamp(round((n * 0.5 + 0.5) * 7.0), vec2<f32>(0.0), vec2<f32>(7.0));
    return what + 4.0 * (k.x + 8.0 * k.y);
}

// The part of the sun that reaches a place, by the pixel of the view there, and what that shows and how it faces, by which a finer picture
// finds the one of these that is like its own pixel (last.wgsl).
fn sun_at(at: vec2<f32>, s: vec4<f32>) -> f32 {
    // the water's shadows are on the bed
    if (s.w == WATER || shadow().z == 0.0) { return 1.0; }
    let n = normal_of(s);
    let q = point_of(at, s.z);
    var sun = 1.0;
    if (has_map() && s.w != MODEL) { sun = mix(1.0, relief(q.xz).z, 0.6); }
    let near = btm_picture_pixel(R_reach, vec2<i32>(at) / 16);
    if (near.r == 0.0) { return sun; }
    // turned from the sun: nothing else makes it darker
    if (s.w == MODEL && dot(n, SUN) <= -0.25) { return 0.0; }
    let way = SUN / length(SUN.xz);
    sun *= 1.0 - hidden(q + n * select(0.0, 1.5, s.w == MODEL), way, 420.0, 0.018 * shadow().y, 48, 0.0, tops_of(near));
    // a side turned from the sun is in its own shadow
    if (s.w == MODEL) { return min(sun, smoothstep(-0.25, 0.15, dot(n, SUN))); }
    // the ground is darker close to what stands on it
    return sun * (1.0 - 0.35 * cast_at(q.xz, 6.0628663).r);
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let s = shape_px(px(at));
    return vec4<f32>(sun_at(at, s), 0.0, 0.0, like(s.w, s.xy) / 255.0);
}
