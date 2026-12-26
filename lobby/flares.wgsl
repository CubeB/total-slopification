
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

// Lens flares. Each is two values: its place, size and strength; its colour. It has nine parts: the star, the streak, six ghosts on the line
// through the view's middle, and the halo. How much of a light the lens sees is told by the picture itself.
struct Flare { at: vec2<f32>, size: f32, strong: f32 }

// Less near the view's edge, and none in the dark.
fn flare(i: i32) -> Flare {
    let v = btm_data(i * 2);
    let size = btm_view.size;
    let edge = min(min(v.x, size.x - v.x), min(v.y, size.y - v.y));
    if (edge < 0.0) { return Flare(v.xy, v.z, 0.0); }
    var seen = 0.0;
    for (var k = 0; k < 9; k++) {
        let q = floor(v.xy) + vec2<f32>(f32(k % 3 - 1), f32(k / 3 - 1)) * 3.0 + 0.5;
        if (all(q >= vec2<f32>(0.0)) && all(q < size) && btm_sight(q) != 0) { seen += 1.0; }
    }
    let strong = clamp(v.w, 0.0, 16.0) * min(edge / (min(size.x, size.y) * 0.12), 1.0) * seen / 9.0;
    return Flare(v.xy, v.z, select(0.0, strong, strong > 0.002 && v.z > 0.0));
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let i = shape / 9;
    let k = shape % 9;
    let f = flare(i);
    if (f.strong <= 0.0) { return BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0)); }
    // With many at once each is fainter, what crosses the whole picture most of all: together they stay about as bright as a few. And a
    // battle's many leave the picture its contrast.
    var all_ = 0.0;
    var squares = 0.0;
    for (var j = 0; j < btm_shapes() / 9; j++) {
        let s = flare(j).strong;
        all_ += s;
        squares += s * s;
    }
    let few = min(6.0 * squares / (all_ * all_), 1.0);
    let near = sqrt(few) / (1.0 + 0.02 * all_);
    let far = few / (1.0 + 0.16 * all_);
    let size = min(f.size, 320.0);
    var at = f.at;
    var half = vec2<f32>(size * 1.7);
    var light = f.strong * near;
    var tint = vec3<f32>(1.0);
    var kind = 0.0;
    if (k == 1) {
        half = vec2<f32>(size * 6.5, size * 0.42);
        light = f.strong * sqrt(far) * 0.8;
        tint = vec3<f32>(0.55, 0.8, 1.35);
        kind = 1.0;
    } else if (k > 1) {
        // how far along the line, how wide and how bright
        let g = array<vec3<f32>, 7>(vec3<f32>(0.42, 0.30, 0.20), vec3<f32>(0.68, 0.16, 0.30), vec3<f32>(1.22, 0.42, 0.14), vec3<f32>(1.45, 0.20, 0.28),
            vec3<f32>(1.78, 0.66, 0.11), vec3<f32>(2.15, 0.34, 0.18), vec3<f32>(1.6, 2.4 / 1.4, 0.22))[k - 2];
        at += (btm_view.size * 0.5 - f.at) * g.x;
        half = vec2<f32>(sqrt(size) * 7.0 * g.y * 1.4);
        light = f.strong * far * g.z;
        tint = array<vec3<f32>, 7>(vec3<f32>(1.0, 0.75, 0.45), vec3<f32>(0.6, 1.0, 0.8), vec3<f32>(0.7, 0.8, 1.4), vec3<f32>(1.3, 0.6, 0.9),
            vec3<f32>(0.6, 1.1, 1.2), vec3<f32>(1.2, 0.9, 0.5), vec3<f32>(1.0))[k - 2];
        kind = select(2.0, 3.0, k == 8);
    }
    let c = side(corner);
    return BtmCorner(at + c * half, vec4<f32>(c, kind, 0.0), vec4<f32>(btm_data(i * 2 + 1).rgb * tint * light, 0.0), vec4<f32>(0.0));
}

fn paint(i: BtmPoint) -> vec4<f32> {
    let p = i.a.xy;
    let kind = round(i.a.z);
    // a lens bends red, green and blue a little differently: each has a size of its own
    let split = vec3<f32>(1.0, 1.035, 1.075);
    let r = length(p) * split;
    var v = vec3<f32>(0.0);
    if (kind == 0.0) {
        // the star: a hot core, a soft veil, six long rays and many fine ones
        let a = atan2(p.y, p.x) + 0.26;
        let long = pow(abs(cos(a * 3.0)), 90.0);
        let fine = pow(abs(cos(a * 11.0 + sin(a * 5.0) * 1.3)), 24.0) * (0.55 + 0.45 * sin(a * 7.0));
        v = exp(-r * r * 110.0) * 1.8 + exp(-r * 8.0) * 0.65 + (long * exp(-r * 3.0) * 1.5 + fine * exp(-r * 5.5) * 0.9) * smoothstep(vec3<f32>(0.0), vec3<f32>(0.06), r);
        v *= 1.0 - smoothstep(vec3<f32>(0.6), vec3<f32>(1.0), r);
    } else if (kind == 1.0) {
        // the streak
        let y = p.y * p.y;
        v = (exp(-y * 260.0) * 0.85 + exp(-y * 22.0) * 0.16 * (1.0 - y)) * pow(max(1.0 - abs(p.x) * split, vec3<f32>(0.0)), vec3<f32>(2.6));
    } else if (kind == 2.0) {
        // a ghost: the picture of the lens's opening, six-sided, with a lighter edge
        let q = abs(p);
        let hex = max(q.x * 0.866 + q.y * 0.5, q.y) * vec3<f32>(1.0, 1.06, 1.13);
        v = (1.0 - smoothstep(vec3<f32>(0.80), vec3<f32>(0.92), hex)) * (0.45 + 0.55 * smoothstep(vec3<f32>(0.35), vec3<f32>(0.86), hex));
    } else {
        // the halo: a thin ring of the colours in turn
        let d = (length(p) - vec3<f32>(0.90, 0.865, 0.83)) / 0.032;
        v = exp(-d * d) * (0.6 + 0.4 * sin(atan2(p.y, p.x) * 3.0 + 1.0));
    }
    return vec4<f32>(i.b.rgb * v, 0.0);
}
