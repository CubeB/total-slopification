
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

// Four fields of smooth noise that repeat, all with their mean near 0.5. Drawn once.
const FIRST = array<i32, 4>(4, 4, 5, 8);
// the least and the most that each field has, which are to be 0 and 1
const LEAST = vec4<f32>(-0.67703614, -0.70665592, -0.64423320, -0.80568783);
const MOST = vec4<f32>(0.80264217, 0.84550649, 0.69161049, 0.74199716);

fn hash(x: u32, y: u32, s: u32) -> f32 {
    var h = (x * 0x9e3779b1u) ^ (y * 0x85ebca6bu) ^ (s * 0xc2b2ae35u);
    h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
    h = (h ^ (h >> 12u)) * 0x297a2d39u;
    return f32(h ^ (h >> 15u)) / 4294967295.0;
}

// Each corner has a slope of its own, so that no line of the grid shows.
fn slope(c: vec2<i32>, cells: i32, s: u32, f: vec2<f32>) -> f32 {
    let q = vec2<u32>(c % cells);
    let a = hash(q.x, q.y, s) * TAU;
    return cos(a) * f.x + sin(a) * f.y;
}

fn extent() -> vec2<f32> { return vec2<f32>(256.0); }

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let p = floor(at);
    var out: vec4<f32>;
    for (var c = 0; c < 4; c++) {
        var v = 0.0;
        for (var o = 0; o < 4; o++) {
            let cells = FIRST[c] << u32(o);
            let q = p * f32(cells) / 256.0;
            let i = vec2<i32>(q);
            let f = q - vec2<f32>(i);
            let u = f * f * (3.0 - 2.0 * f);
            let s = u32(c * 8 + o + 1);
            let top = mix(slope(i, cells, s, f), slope(i + vec2<i32>(1, 0), cells, s, f - vec2<f32>(1.0, 0.0)), u.x);
            let low = mix(slope(i + vec2<i32>(0, 1), cells, s, f - vec2<f32>(0.0, 1.0)), slope(i + vec2<i32>(1, 1), cells, s, f - vec2<f32>(1.0, 1.0)), u.x);
            v += mix(top, low, u.y) * pow(0.5, f32(o));
        }
        out[c] = v;
    }
    return floor(clamp((out - LEAST) / (MOST - LEAST), vec4<f32>(0.0), vec4<f32>(1.0)) * 255.0) / 255.0;
}
