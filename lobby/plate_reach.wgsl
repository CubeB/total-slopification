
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

// The things from the lowest up: the order is a list of its own, which starts at the value that the first one names last.
fn thing_of(shape: i32) -> i32 { return i32(btm_data(i32(btm_data(0).w) + shape / 4)[shape % 4]); }

// Wreckage: plates with six sides. Columns: x, y, height, size, three angles, red, green, blue, heat.
struct ShardAt {
    // from its middle, on the map's axes
    p: vec3<f32>,
    n: vec3<f32>,
}

fn turned_by(v: vec3<f32>, a: vec3<f32>) -> vec3<f32> {
    let s = sin(a);
    let c = cos(a);
    let x = vec3<f32>(v.x, c.x * v.y - s.x * v.z, s.x * v.y + c.x * v.z);
    let y = vec3<f32>(c.y * x.x + s.y * x.z, x.y, -s.y * x.x + c.y * x.z);
    return vec3<f32>(c.z * y.x - s.z * y.y, s.z * y.x + c.z * y.y, y.z);
}

fn shard_corner(i: i32, size: f32, turn: vec4<f32>, least: f32) -> ShardAt {
    let face = i / 6;
    let k = array<i32, 6>(0, 1, 2, 2, 1, 3)[i % 6];
    let axis = face / 2;
    let side = f32(face & 1) * 2.0 - 1.0;
    let a = f32(k & 1) * 2.0 - 1.0;
    let b = f32(k >> 1u) * 2.0 - 1.0;
    var n = vec3<f32>(side, 0.0, 0.0);
    var v = vec3<f32>(side, a, b);
    if (axis == 1) {
        n = vec3<f32>(0.0, side, 0.0);
        v = vec3<f32>(b, side, a);
    } else if (axis == 2) {
        n = vec3<f32>(0.0, 0.0, side);
        v = vec3<f32>(a, b, side);
    }
    // torn: each of its four corners is as far out as chance has it
    let id = turn.w * 41.0 + v.x * 2.3 + v.z * 5.1;
    let torn = 0.55 + 0.45 * fract(sin(vec2<f32>(id, id + 7.7)) * 4375.85);
    let half = vec3<f32>(size * 0.5 * torn.x, max(size * 0.05, 0.4), size * 0.34 * torn.y);
    return ShardAt(turned_by(v * max(half, vec3<f32>(least, 0.4, least)), turn.xyz), turned_by(n, turn.xyz));
}

struct Shard { at: vec2<f32>, h: f32, size: f32, turn: vec4<f32>, rgb: vec4<f32> }

fn shard_of(shape: i32) -> Shard {
    let r = row_of(thing_of(shape));
    let size = max(col(r, 3), 0.0);
    let rgb = vec3<f32>(col(r, 7), col(r, 8), col(r, 9));
    let seed = fract(size * 0.731 + rgb.r * 5.13 + rgb.g * 9.71 + rgb.b * 3.37);
    return Shard(vec2<f32>(col(r, 0), col(r, 1)) - frame(), col(r, 2), size, vec4<f32>(col(r, 4), col(r, 5), col(r, 6), seed), vec4<f32>(rgb, clamp(col(r, 10), 0.0, 1.0)));
}

fn glowing(heat: f32) -> vec3<f32> { return mix(vec3<f32>(0.85, 0.10, 0.02), vec3<f32>(1.0, 0.72, 0.30), heat) * heat; }

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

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

// Where the shadows of wreckage may be, in blocks: from each piece, away from the sun, to the ground.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let s = shard_of(shape);
    let foot = vec2<f32>(s.at.x, s.at.y + s.h * 0.5);
    let ground = max(btm_map_height(foot + btm_view.camera), btm_view.sea);
    let fall = clamp(s.h - ground, 0.0, 600.0) + 12.0;
    let to = vec2<f32>(foot.x - SUN.x * fall, foot.y - SUN.z * fall - (s.h - fall) * 0.5);
    let along = normalize(to - s.at + vec2<f32>(0.001, 0.0));
    let across = vec2<f32>(-along.y, along.x);
    let wide = s.size + 24.0 + select(0.0, 24.0, ground <= btm_view.sea);
    let c = side(corner);
    let end = select(s.at - along * wide, to + along * wide, c.x > 0.0);
    return BtmCorner(end + across * c.y * wide, vec4<f32>(1.0, 0.0, as_top(s.h + s.size * 1.5), 0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return p.a; }
