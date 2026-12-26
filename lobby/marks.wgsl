const R_noise: i32 = 0;
const R_tags: i32 = 1;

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

// Lists as the scripts give them, a call after the other, each a column for each argument. The value 0 is the view's corner in the
// frame, the number of calls and that of the lamps, which are at the end; then come the calls: their first shape, how many, the value
// at which the columns start, and a number of the call's own.
struct Row { n: i32, i: i32, start: i32, kind: f32 }

fn row_of(shape: i32) -> Row {
    let calls = i32(btm_data(0).z);
    for (var k = 1; k <= calls; k++) {
        let c = btm_data(k);
        if (shape < i32(c.x + c.y)) { return Row(i32(c.y), shape - i32(c.x), i32(c.z), c.w); }
    }
    return Row(1, 0, 0, 0.0);
}

fn col(r: Row, k: i32) -> f32 { return btm_data(r.start + k * ((r.n + 3) / 4) + r.i / 4)[r.i % 4]; }

fn beside(r: Row, by: i32) -> Row { return Row(r.n, r.i + by, r.start, r.kind); }

fn frame() -> vec2<f32> { return btm_data(0).xy; }

fn noise(p: vec2<f32>) -> vec4<f32> { return btm_picture(R_noise, p * 256.0); }

// The height of a crater at a place in its radii from its middle, in its depth: a bowl, a rim thrown up around it, and lumps. The noise
// is the map's, so no two are the same.
fn dish(p: vec2<f32>, m: vec2<f32>) -> f32 {
    let n = noise(m * 0.0043);
    let f = noise(m * 0.017);
    let r = length(p) * (1.0 + (n.x - 0.5) * 0.24 + (f.y - 0.5) * 0.12);
    let b = min(r / 0.84, 1.0);
    let ledge = 0.10 * smoothstep(0.42, 0.50, r) * (1.0 - smoothstep(0.60, 0.80, r));
    let rim = 0.46 * bump(r - 0.93, 0.12) * (0.7 + 0.6 * n.y);
    let lumps = (f.z - 0.5) * 0.15 * (1.0 - smoothstep(0.85, 1.6, r)) * smoothstep(0.15, 0.6, r);
    return -(1.0 - b * b) * (1.0 - 0.25 * b) + ledge + rim + lumps;
}

// Its slope to the right and down, as steep as it is drawn.
fn dish_slope(at: vec2<f32>, m: vec2<f32>, radius: f32) -> vec2<f32> {
    let d = max(0.025, 1.0 / radius);
    let p = at / radius;
    let x = dish(p + vec2<f32>(d, 0.0), m + vec2<f32>(d * radius, 0.0)) - dish(p - vec2<f32>(d, 0.0), m - vec2<f32>(d * radius, 0.0));
    let y = dish(p + vec2<f32>(0.0, d), m + vec2<f32>(0.0, d * radius)) - dish(p - vec2<f32>(0.0, d), m - vec2<f32>(0.0, d * radius));
    return vec2<f32>(x, y) / (2.0 * d) * 0.58;
}

// A crater's quad, in its radii.
const CRATER = 2.3;

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

// What takes effects and what gives light, as tags.wgsl puts it down: how well a pixel is seen (0 to 2), 4 where it is the terrain's own,
// 8 where it gives light, 16 for a beam, 32 where it is a model, 64 for a picture of an explosion, a flame or a shell, 128 where explosions throw so much light that nothing shows on it.
fn mask_at(p: vec2<i32>) -> u32 {
    if (any(p < vec2<i32>(0)) || any(p >= px(btm_view.size))) { return 0u; }
    return u32(btm_picture_pixel(R_tags, p).r * 255.0 + 0.5);
}

// Whether any of the pixels from `p` on gives light, in a square of `side` of them each way, an even number. The third number of the tags is 1
// where one does, and a read between four pixels has a share of each.
fn any_gives(p: vec2<i32>, side: i32) -> bool {
    let n = side / 2;
    for (var i = 0; i < n * n; i++) {
        let q = vec2<f32>(p + 2 * vec2<i32>(i % n, i / n)) + 1.0;
        if (btm_picture(R_tags, q / btm_view.scale).b > 0.0) { return true; }
    }
    return false;
}

// What a pixel shows, and how it faces (lib/seen.wgsl).
fn shown_at(p: vec2<i32>) -> f32 { return round(btm_picture_pixel(R_tags, p).g * 255.0); }

fn ground_at(p: vec2<i32>) -> bool {
    let m = mask_at(p);
    return (m & 4u) != 0u && (m & 3u) != 0u;
}

// The terrain's own pixel, with most of its neighbours the terrain's too.
fn is_ground(p: vec2<i32>) -> bool {
    if (!ground_at(p)) { return false; }
    let k = fine();
    return u32(ground_at(p + vec2<i32>(k, 0))) + u32(ground_at(p - vec2<i32>(k, 0)))
        + u32(ground_at(p + vec2<i32>(0, k))) + u32(ground_at(p - vec2<i32>(0, k))) >= 2u;
}

// Marks pressed into the ground: how deep, and the light on the rim. Columns: ax, ay, bx, by, half width, phase, alpha; the call's number
// is the kind: 0 a tread, 1 a wheel, 2 a foot, 3 a crater, whose middle is a. The picture's fourth number is 1 where any is (land.wgsl). A corner has its place along from a and across; the length,
// half width, phase and alpha; the way to the sun, along and across, and the kind.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let a = vec2<f32>(col(r, 0), col(r, 1)) - frame();
    let half = col(r, 4);
    let alpha = clamp(col(r, 6), 0.0, 1.0);
    let c = side(corner);
    let sun = vec2<f32>(-0.954, 0.298);
    if (r.kind == 3.0) {
        let at = c * half * CRATER;
        return BtmCorner((a + at) * finest(), vec4<f32>(at, 0.0, 0.0), vec4<f32>(0.0, half, 0.0, alpha), vec4<f32>(sun, 3.0, 0.0));
    }
    let d = vec2<f32>(col(r, 2), col(r, 3)) - frame() - a;
    let l = length(d);
    let along = select(vec2<f32>(1.0, 0.0), d / max(l, 0.001), l > 0.001);
    let across = vec2<f32>(-along.y, along.x);
    let at = vec2<f32>(select(l + 2.0, -2.0, c.x < 0.0), c.y * (half + 2.0));
    return BtmCorner((a + along * at.x + across * at.y) * finest(), vec4<f32>(at, 0.0, 0.0), vec4<f32>(l, half, col(r, 5), alpha), vec4<f32>(dot(sun, along), dot(sun, across), r.kind, 0.0));
}

fn oval(p: vec2<f32>, mid: vec2<f32>, r: vec2<f32>) -> f32 {
    let q = (p - mid) / max(r, vec2<f32>(0.4));
    return 1.0 - smoothstep(0.65, 1.25, length(q));
}

fn pressed(at: vec2<f32>, how: vec4<f32>, kind: f32) -> f32 {
    let v = abs(at.y);
    if (kind == 2.0) {
        // a sole and a heel
        let sole = oval(at, vec2<f32>(how.x * 0.66, 0.0), vec2<f32>(how.x * 0.36, how.y));
        let heel = oval(at, vec2<f32>(how.x * 0.14, 0.0), vec2<f32>(how.x * 0.18, how.y * 0.75));
        return max(sole, heel);
    }
    let in_ = (1.0 - smoothstep(how.y - 0.6, how.y + 0.6, v)) * smoothstep(-0.5, 0.5, at.x) * (1.0 - smoothstep(how.x - 0.5, how.x + 0.5, at.x));
    if (kind == 1.0) { return in_ * (0.6 + 0.25 * bump(v, how.y * 0.5)); }
    // the tread's bars
    let bar = 0.5 + 0.5 * cos((how.z + at.x) * TAU / 3.0);
    let edge = bump(v - how.y * 0.72, max(how.y * 0.22, 0.7));
    return in_ * (0.34 + 0.22 * bar + 0.20 * edge);
}

// A crater's part of the marks: dark where it is burnt or turned from the sun, and light on what faces it.
fn crater(at: vec2<f32>, pos: vec2<f32>, radius: f32) -> vec2<f32> {
    let m = map_at(pos);
    let slope = dish_slope(at, m, radius);
    let sun = normalize(SUN);
    let facing = dot(normalize(vec3<f32>(-slope.x, 1.0, -slope.y)), sun) / sun.y - 1.0;
    let r = length(at) / radius;
    let grain = noise(m * 0.021);
    // soot in the bowl, and rays of it thrown out
    let way = at / max(length(at), 0.01);
    let ray = noise(way * 0.33 + (m - at) * 0.0007);
    let rays = smoothstep(0.46, 0.78, ray.x * 0.7 + ray.w * 0.3) * smoothstep(0.55, 0.95, r) * (1.0 - smoothstep(1.0, 2.2, r + (grain.x - 0.5) * 0.5));
    let soot = (1.0 - smoothstep(0.35, 1.45, r + (grain.y - 0.5) * 0.5)) * (0.30 + 0.22 * grain.z);
    let dark = soot + rays * 0.42 + clamp(-facing, 0.0, 1.0) * 0.72;
    return vec2<f32>(min(dark, 0.94), min(max(facing, 0.0) * 2.0, 1.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let here = p.at / finest();
    if (!is_ground(px(here))) { return vec4<f32>(0.0); }
    let kind = round(p.c.z);
    if (kind == 3.0) { return vec4<f32>(crater(p.a.xy, here, max(p.b.y, 1.0)) * p.b.w, 0.0, 1.0); }
    let deep = pressed(p.a.xy, p.b, kind);
    // the wall of the mark that faces the sun is the one away from it: it is deeper on its sunny side
    let rim = max(pressed(p.a.xy + p.c.xy * 1.3, p.b, kind) - deep, 0.0);
    return vec4<f32>(vec2<f32>(deep * 0.65, rim * 0.5) * p.b.w, 0.0, 1.0);
}
