const R_noise: i32 = 0;
const R_shape: i32 = 1;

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

// The strongest lights, in the last values: place and height and radius, then the colour.
fn lamps() -> i32 { return i32(btm_data(0).w); }

struct Lamp { at: vec2<f32>, h: f32, radius: f32, rgb: vec3<f32> }

fn lamp(i: i32) -> Lamp {
    let first = btm_count() - 2 * lamps();
    let a = btm_data(first + i * 2);
    return Lamp(a.xy, a.z, a.w, btm_data(first + i * 2 + 1).rgb);
}

fn noise(p: vec2<f32>) -> vec4<f32> { return btm_picture(R_noise, p * 256.0); }

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

// Trails of vapour. Columns: ax, ay, bx, by, half width at a and b, height at a and b, alpha at a and b, red, green, blue. Two pieces with
// an end at one place, one after the other in the list, share one cross-section there. A piece has three rectangles: itself, and an end
// where nothing goes on, which fades out. A corner has: across from -1 to 1, half the width, the height, the alpha; the colour and the sun
// on it; the lights on it.

// The least half width as it is drawn: the picture is half as large as the view.
const THIN = 2.4;

struct Piece { a: vec2<f32>, b: vec2<f32>, way: vec2<f32>, long: f32 }

fn piece(r: Row) -> Piece {
    let a = vec2<f32>(col(r, 0), col(r, 1));
    let b = vec2<f32>(col(r, 2), col(r, 3));
    let l = distance(a, b);
    return Piece(a, b, (b - a) / max(l, 0.0001), l);
}

struct Joint { found: bool, side: vec2<f32> }

// The way across at an end: square to the mean of the two directions that meet there.
fn joint(r: Row, own: Piece, end: i32) -> Joint {
    let here = select(own.a, own.b, end == 1);
    let straight = vec2<f32>(-own.way.y, own.way.x);
    for (var i = 0; i < 2; i++) {
        let n = beside(r, 1 - 2 * abs(i - end));
        if (n.i < 0 || n.i >= n.n) { continue; }
        let o = piece(n);
        let at_a = all(o.a == here);
        if (o.long <= 0.001 || !(at_a || all(o.b == here))) { continue; }
        // of two pieces that both start here, or both end, one goes the other way
        let way = select(o.way, -o.way, at_a == (end == 0));
        let s = own.way + way;
        let l = length(s);
        // half of it is the cosine of half the turn: the ribbon keeps its width in a bend, and a sharp one is no bend
        if (l < 1.2) { return Joint(true, straight); }
        return Joint(true, vec2<f32>(-s.y, s.x) * 2.0 / (l * l));
    }
    return Joint(false, straight);
}

fn falls(at: vec2<f32>, h: f32, half: f32) -> vec3<f32> {
    var sum = vec3<f32>(0.0);
    for (var i = 0; i < min(lamps(), 48); i++) {
        let l = lamp(i);
        let d = vec3<f32>(l.at - at, (l.h - h) * 0.5);
        let k = max(1.0 - max(length(d) - half, 0.0) / l.radius, 0.0);
        sum += l.rgb * k * k;
    }
    return sum;
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let own = piece(r);
    let part = corner / 6;
    let gone = BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
    if (own.long <= 0.001) { return gone; }
    let c = side(corner);
    // which end of the piece this corner is at, and how far past it
    let end = select(part - 1, i32(c.x > 0.0), part == 0);
    let j = joint(r, own, end);
    var alpha = col(r, 8 + end);
    let given = col(r, 4 + end);
    let half = max(given, THIN);
    var past = 0.0;
    if (part > 0) {
        if (j.found || alpha <= 0.01) { return gone; }
        if (c.x > 0.0) {
            past = half * 0.8 * select(1.0, -1.0, end == 0);
            alpha = 0.0;
        }
    }
    // one that is drawn wider is fainter
    if (given < half) { alpha *= pow(max(given / half, 0.0), 0.7); }
    let here = select(own.a, own.b, end == 1);
    let at = here - frame() + j.side * half * c.y + own.way * past;
    let h = col(r, 6 + end);
    let sun = -(j.side.x * 0.75 + j.side.y * 0.66) * c.y;
    return BtmCorner(at, vec4<f32>(c.y, half, h, alpha), vec4<f32>(col(r, 10), col(r, 11), col(r, 12), sun), vec4<f32>(falls(here - frame(), h, given), 0.0));
}

// How much of what is behind it a trail hides.
fn trail_at(p: BtmPoint, fine: vec4<f32>, n: vec4<f32>, wide: f32) -> f32 {
    let v = abs(p.a.x);
    // the wider it is, the more it is torn; a thin one is a clean line
    let torn = v + ((n.x - 0.5) * 0.9 + (fine.y - 0.5) * 0.6) * wide;
    let body = (1.0 - smoothstep(0.12, 0.95, torn)) * (1.0 - smoothstep(0.7, 1.0, v));
    var alpha = body * p.a.w * mix(1.0, 0.55 + 0.9 * fine.x, 0.4 + 0.5 * wide);
    let s = shape_px(px(p.at));
    if (s.w == MODEL) { alpha *= 1.0 - smoothstep(2.0, 10.0, s.z - p.a.z - p.a.y); }
    return clamp(alpha, 0.0, 1.0);
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let t = btm_view.time;
    let m = map_at(p.at) + vec2<f32>(0.0, p.a.z * 0.5);
    let n = noise(m / 118.0 + vec2<f32>(t * 0.006, -t * 0.004));
    let fine = noise(m / 41.0 + n.zw * 0.10);
    let wide = smoothstep(2.0, 9.0, p.a.y);
    let alpha = trail_at(p, fine, n, wide);
    if (alpha < 0.002) { return vec4<f32>(0.0); }
    let sun = 0.86 + 0.24 * p.b.w + 0.35 * (fine.z - 0.5) * wide;
    let c = p.b.rgb * sun + p.c.rgb * (p.b.rgb * 0.8 + 0.12);
    return vec4<f32>(c / (1.0 + 0.25 * max(top_of(c) - 0.6, 0.0)), alpha);
}
