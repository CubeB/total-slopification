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

// Smoke. Columns: x, y, height, radius, alpha, red, green, blue, seed. A corner has its place in the puff, in its radii, a height half way
// up it and the alpha; the colour; the light that falls on it, and the way that comes from.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let at = vec2<f32>(col(r, 0), col(r, 1)) - frame();
    let h = col(r, 2);
    let radius = col(r, 3);
    var sum = vec3<f32>(0.0);
    var way = vec2<f32>(0.0);
    for (var i = 0; i < lamps(); i++) {
        let l = lamp(i);
        // a light within the smoke lights it from all around
        let d = vec3<f32>(l.at - at, (l.h - h) * 0.5);
        let far = length(d);
        let wide = max(l.radius, 1.0);
        let k = pow(max(1.0 - max(far - radius * 0.5, 0.0) / wide, 0.0), 2.0);
        sum += l.rgb * k;
        way += d.xy * k * top_of(l.rgb) * l.radius / wide / max(far + radius * 0.5, 1.0);
    }
    let c = side(corner) * 1.15;
    way /= max(length(way), 1.0);
    return BtmCorner(at + c * radius, vec4<f32>(c, h + radius * 0.5, col(r, 4)), vec4<f32>(col(r, 5), col(r, 6), col(r, 7), way.x), vec4<f32>(sum, way.y));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let off = p.a.xy;
    let r = length(off);
    let seed = fract(sin(col(row_of(p.shape), 8) * vec3<f32>(12.9898, 78.233, 37.719)) * 43758.547);
    let a = seed.x * TAU;
    let turned = vec2<f32>(cos(a) * off.x - sin(a) * off.y, sin(a) * off.x + cos(a) * off.y);
    let n = noise(turned * 0.13 + seed.yz);
    let fine = noise(turned * 0.31 + seed.zx + n.xy * 0.08);
    let lumps = n.z * 0.62 + fine.w * 0.38;
    let body = smoothstep(0.0, 0.5, 1.0 - r + (lumps - 0.5) * 1.05);
    var alpha = body * (1.0 - smoothstep(0.85, 1.15, r)) * p.a.w;
    // behind what is nearer to the eye
    let s = shape_px(px(p.at));
    alpha *= 1.0 - smoothstep(4.0, 26.0, s.z - p.a.z) * select(0.0, 1.0, s.w == MODEL);
    if (alpha < 0.002) { return vec4<f32>(0.0); }
    // a ball, with lumps
    let normal = normalize(vec3<f32>(off + (fine.xy - 0.5) * 0.9 + (n.xy - 0.5) * 0.7, 0.75));
    let sun = 0.62 + 0.5 * dot(normal, normalize(vec3<f32>(-0.62, -0.55, 0.6))) * (0.6 + 0.4 * lumps);
    let from_light = 0.45 + 0.55 * dot(normal.xy, vec2<f32>(p.b.w, p.c.w));
    let c = p.b.rgb * sun + p.c.rgb * max(from_light, 0.0) * (p.b.rgb * 0.8 + 0.12);
    return vec4<f32>(c / (1.0 + 0.25 * top_of(c)), alpha);
}
