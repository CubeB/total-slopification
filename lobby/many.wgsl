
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

fn part() -> f32 { return 1.0; }

// A shockwave's part at a place: how the picture is bent, and the light and the dark on it. A ring is two values: its middle, radius
// and width; its strength.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let g = btm_data(shape * 2);
    let c = side(corner) * (g.z + g.w);
    return BtmCorner((g.xy + c) * part(), vec4<f32>(c, g.zw), btm_data(shape * 2 + 1), vec4<f32>(0.0));
}

fn ring_at(p: BtmPoint) -> vec4<f32> {
    let r = length(p.a.xy);
    let x = (r - p.a.z) / max(p.a.w, 1.0);
    if (abs(x) >= 1.0 || r < 0.001) { return vec4<f32>(0.0); }
    let w = (1.0 - x * x) * (1.0 - x * x);
    let strong = clamp(p.b.x / 6.0, 0.0, 1.5);
    let lead = bump(x - 0.42, 0.16) * 0.20 * strong;
    let trail = bump(x + 0.35, 0.30) * 0.07 * strong;
    return vec4<f32>(-p.a.xy / r * p.b.x * w, lead, trail);
}

// The bends by the square of their strength, the sum of the squares, and that of the strengths, in steps of 16 pixels.
fn paint(p: BtmPoint) -> vec4<f32> {
    let v = ring_at(p).xy / 16.0;
    let s = dot(v, v);
    return vec4<f32>(v * s, s, sqrt(s));
}
