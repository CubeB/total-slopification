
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

// The one shape is the whole of what is drawn on; `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let c = side(corner) * 0.5 + 0.5;
    return BtmCorner(c * extent(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at); }

// A tile of 24 by 24 cells of two moving fields of points, and for each how far the nearest edge between two of its cells is. The lines
// are drawn from it where the tile is read, as wide in pixels whatever the size of a cell.
// The tile's side goes with how much work the steps may do. One smaller than the picture, which itself repeats, has a pixel of what is
// past each of its edges around it, so that it can be read as one that repeats (lib/slope.wgsl, `web_at`).
const CELLS = 24;

fn extent() -> vec2<f32> {
    let wide = btm_data(0).x;
    return vec2<f32>(select(wide + 2.0, 768.0, wide >= 768.0));
}

fn hash(c: vec2<i32>, salt: u32) -> vec2<f32> {
    let w = vec2<u32>((c % CELLS + CELLS) % CELLS);
    var v = vec2<u32>(w.x + salt * 57u, w.y + salt * 131u) * 1664525u + 1013904223u;
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    return vec2<f32>(v & vec2<u32>(0xffffu)) / 65535.0;
}

fn cells(p: vec2<f32>, salt: u32, t: f32) -> vec2<f32> {
    let base = vec2<i32>(floor(p));
    var f1 = 9.0;
    var f2 = 9.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            let c = base + vec2<i32>(i, j);
            let h = hash(c, salt);
            let q = vec2<f32>(c) + 0.5 + 0.42 * sin(t * (0.8 + 0.9 * h.yx) + TAU * h) - p;
            let d = length(q);
            f2 = min(f2, max(f1, d));
            f1 = min(f1, d);
        }
    }
    return vec2<f32>(f1, f2 - f1);
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let wide = btm_data(0).x;
    let p = select(at - 1.0, at, wide >= 768.0) * f32(CELLS) / wide;
    let t = btm_view.time;
    // whole numbers of waves over the tile, so that it still repeats
    let k = TAU / f32(CELLS);
    let a = p + 0.20 * sin(k * (p.yx * vec2<f32>(9.0, 7.0) + vec2<f32>(4.0, 8.0) * p) + vec2<f32>(t * 0.6, -t * 0.5));
    let b = p + 0.20 * sin(k * (p.yx * vec2<f32>(-7.0, 8.0) + vec2<f32>(6.0, -4.0) * p) + vec2<f32>(-t * 0.55, t * 0.65));
    let one = cells(a, 1u, t);
    let two = cells(b, 2u, t * 1.13);
    return vec4<f32>(one.y, two.y, one.x, two.x);
}
