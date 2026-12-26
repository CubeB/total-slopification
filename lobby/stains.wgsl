const R_noise: i32 = 0;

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

// Soot, singed ground, oil, and how thin the oil is. Each hides a part of what is left, so what is added up is the logarithm of what is
// left. Columns: x, y, radius, alpha; the call's number is 1 for oil.
const REACH = 2.2;
const POOL = 1.6;

// What makes a stain differ from others: it is the map's place, so that it keeps its look as the view goes along.
fn seed(at: vec2<f32>) -> f32 {
    let q = vec2<u32>(vec2<i32>(round(map_at(at) / 4.0)));
    var h = (q.x * 0x9e3779b1u) ^ (q.y * 0x85ebca6bu);
    h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
    h = (h ^ (h >> 12u)) * 0x297a2d39u;
    return f32((h ^ (h >> 15u)) & 0xffffu) / 65536.0;
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let at = vec2<f32>(col(r, 0), col(r, 1)) - frame();
    let c = side(corner) * select(REACH, POOL, r.kind > 0.5);
    return BtmCorner(at + c * col(r, 2), vec4<f32>(c, col(r, 2), col(r, 3)), vec4<f32>(r.kind, seed(at), 0.0, 0.0), vec4<f32>(0.0));
}

fn stain(p: BtmPoint) -> vec4<f32> {
    let off = p.a.xy;
    let r = length(off);
    let alpha = clamp(p.a.w, 0.0, 1.0);
    let m = map_at(p.at);
    if (p.b.x > 0.5) {
        // a pool with an uneven edge, and drops around it
        if (r >= POOL) { return vec4<f32>(0.0); }
        let n = noise(off * 0.16 + p.b.y * vec2<f32>(7.31, 3.77));
        let edge = r * (1.0 + (n.x - 0.5) * 1.25) + (n.y - 0.5) * 0.22;
        let soft = max(2.0 / max(p.a.z, 2.0), 0.05);
        let pool = 1.0 - smoothstep(0.92 - soft, 0.92 + soft, edge);
        let drops = smoothstep(0.66, 0.70, noise(m / 58.0 + p.b.y).w) * (1.0 - smoothstep(1.05, 1.5, r));
        let thin = smoothstep(0.35, 0.9, edge) * pool;
        return vec4<f32>(0.0, 0.0, max(pool, drops * 0.8) * (1.0 - smoothstep(1.4, POOL, r)), thin) * alpha;
    }
    if (r >= REACH) { return vec4<f32>(0.0); }
    let way = off / max(r, 0.001);
    let ray = noise(way * 0.36 + p.b.y * vec2<f32>(5.13, 9.71));
    let grain = noise(m / 74.0);
    let rough = r + (grain.x - 0.5) * 0.55 + (ray.y - 0.5) * 0.35;
    let core = 1.0 - smoothstep(0.30, 1.05, rough);
    // rays: the farther out, the fewer, and the thinner
    let least = mix(0.40, 0.86, clamp((r - 0.5) / 1.6, 0.0, 1.0));
    let rays = smoothstep(least, least + 0.13, ray.x * 0.8 + ray.w * 0.2 + (grain.z - 0.5) * 0.12) * (1.0 - smoothstep(1.1, REACH, r)) * smoothstep(0.2, 0.7, r);
    let singed = (1.0 - smoothstep(0.7, 1.7, rough)) * 0.75;
    return vec4<f32>(max(core * 0.92, rays * 0.72), max(singed, rays * 0.5), 0.0, 0.0) * alpha;
}

fn paint(p: BtmPoint) -> vec4<f32> { return -log(1.0 - clamp(stain(p), vec4<f32>(0.0), vec4<f32>(0.999))); }
