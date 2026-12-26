const R_shape: i32 = 0;
const R_cast: i32 = 1;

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

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

fn normal_of(s: vec4<f32>) -> vec3<f32> { return vec3<f32>(s.x, sqrt(max(1.0 - s.x * s.x - s.y * s.y, 0.0)), s.y); }

fn point_of(at: vec2<f32>, h: f32) -> vec3<f32> { return vec3<f32>(at.x, h, at.y + h * 0.5); }

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

// The lights. Each is two values: its place, height and radius; its colour, and from 1 to 4 when it casts shadows. A corner has its place on
// the map's axes and its radius, and the second value. They are drawn in a part of the picture, by how fine they are to be in this frame.
fn part() -> f32 { return dense(); }

// A light is as large as what gives it: one at the ground is a ball that stands out of it. Its corner, by how far that is from the middle.
fn lamp(light: i32) -> vec4<f32> { let at = btm_data(light * 2); return vec4<f32>(at.x, at.z + 5.0 + at.w * 0.10, at.y + at.z * 0.5, at.w); }

// How much falls on the surface at a pixel, and how much it throws back like a mirror, with no shadow in the way.
fn lit_by(s: vec4<f32>, to: vec3<f32>, radius: f32) -> vec2<f32> {
    let far = length(to);
    let x = max(1.0 - far / max(radius, 1.0), 0.0);
    if (x <= 0.0) { return vec2<f32>(0.0); }
    let way = to / max(far, 0.01);
    let n = normal_of(s);
    let turned = dot(n, way);
    // it ends softly, and its middle is more than a flat disc when many are laid over each other
    var falls = x * x * (0.4 + 0.6 * x);
    var shine = 0.0;
    let mid = max(dot(n, normalize(way + EYE)), 0.0);
    if (s.w == MODEL) {
        falls *= max((turned + 0.06) / 1.06, 0.0) * 1.25;
        shine = (pow(mid, 26.0) + 0.25 * pow(mid, 6.0)) * smoothstep(0.0, 0.2, turned) * x;
    } else if (s.w == WATER) {
        falls *= max((turned + 0.6) / 1.6, 0.0);
        shine = pow(mid, 60.0) * x * 0.5;
    } else {
        falls *= max((turned + 0.25) / 1.25, 0.0) * 1.1;
    }
    return vec2<f32>(falls, shine);
}

// The lights' own numbers of the frame, the last two of their list: how many numbers of light there are to a pixel of the world, each way, how
// low the lowest top of what flies is, and the highest of what stands and of what flies; the shadows' strength and softness, and how much longer the steps are.
fn dense() -> f32 { return min(btm_data(btm_count() - 2).x, finest()); }
fn shadow_strong() -> f32 { return btm_data(btm_count() - 1).x; }
fn shadow_soft() -> f32 { return btm_data(btm_count() - 1).y; }
fn lowest_flying() -> f32 { return btm_data(btm_count() - 2).y; }
fn tops() -> vec2<f32> { return btm_data(btm_count() - 2).zw; }
fn work() -> vec4<f32> { let v = btm_data(btm_count() - 1); return vec4<f32>(v.z, 1.0, 0.0, 0.0); }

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

// How much of each of the lights that cast shadows is hidden, a number for each. The shapes are tiles of the view for each light: one is drawn only
// where something stands or flies between it and the light, or a model shows in it.
const TILE = 32.0;
const FAR_LEVEL = 5.0;

// Whether anything may be in the way from a tile, whose middle this is, to a light. The field's last level has a share of all that is within half of
// its texel of a place, so places that far apart find it all: along the way, and to its sides as wide as the tile and the light's cone are there.
fn between(mid_: vec2<f32>, low: f32, high: f32, light: vec3<f32>) -> bool {
    let near = vec2<f32>(mid_.x, mid_.y + low * 0.5);
    let far = vec2<f32>(mid_.x, mid_.y + high * 0.5);
    let apart = cast_texel() * 16.0;
    let way = light.xz - (near + far) * 0.5;
    let long = length(way);
    let along = way / max(long, 0.01);
    let across = vec2<f32>(-along.y, along.x);
    let half = TILE * 0.75 + length(far - near) * 0.5;
    let steps = i32(ceil((long + half) / apart)) + 1;
    for (var i = 0; i < steps; i++) {
        let t = f32(i) * apart - half;
        let wide = half + max(t, 0.0) * 0.036 * shadow_soft() + 4.0;
        let beside = i32(ceil(wide / apart));
        for (var k = -beside; k <= beside; k++) {
            let c = btm_picture_level(R_cast, ((near + far) * 0.5 + along * t + across * f32(k) * apart) / cast_texel(), FAR_LEVEL);
            if (c.r + c.b > 0.0) { return true; }
        }
    }
    return false;
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let columns = i32(ceil(btm_view.size.x / TILE));
    let tiles = columns * i32(ceil(btm_view.size.y / TILE));
    let at = lamp(shape / tiles);
    let first = vec2<f32>(f32(shape % tiles % columns), f32(shape % tiles / columns)) * TILE;
    let nothing = BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
    let mid_ = first + TILE * 0.5;
    let off = abs(mid_ - vec2<f32>(at.x, at.z - at.y * 0.5)) - TILE * 0.5;
    if (any(off > vec2<f32>(1.0, 1.12) * at.w)) { return nothing; }
    // what shows there, a little past the tile too, so that a model that only begins in it is found
    var low = 4000.0;
    var high = 0.0;
    var drawn = false;
    for (var i = 0; i < 49; i++) {
        let q = first + (vec2<f32>(f32(i % 7), f32(i / 7)) - 1.0) * TILE * 0.25;
        let s = shape_px(px(held_in(q)));
        low = min(low, s.z);
        high = max(high, s.z);
        drawn = drawn || s.w == MODEL;
    }
    if (!drawn && !between(mid_, low, high, at.xyz)) { return nothing; }
    return BtmCorner(min(first + (side(corner) * 0.5 + 0.5) * TILE, btm_view.size) * part(), at, btm_data(shape / tiles * 2 + 1), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    let s = shape_px(px(at));
    let q = point_of(at, s.z);
    let to = p.a.xyz - q;
    let v = lit_by(s, to, p.a.w);
    var out = vec4<f32>(0.0);
    if (v.x + v.y > 0.004) {
        let across = max(length(to.xz), 0.5);
        // up to a little short of the light, which the thing that gives it may stand around
        let n = normal_of(s);
        out[i32(p.b.w + 0.5) - 1] = hidden(q + n * 1.5, to / across, across - 7.0, 0.036 * shadow_soft(), 22, 0.0, tops()) * shadow_strong();
    }
    return out;
}
