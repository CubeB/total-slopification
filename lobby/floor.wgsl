const R_relief: i32 = 0;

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

fn extent() -> vec2<f32> { return btm_view.size + 8.0; }

// How many cells of the ground a texel of its picture is: one, or some in a very large map.
const RELIEF = 1024.0;
fn relief_cells() -> f32 { let s = btm_map_size() / 16.0; return ceil(max(s.x, s.y) / RELIEF); }

// The ground's height, the mean of those around, and the sun past the hills.
fn relief(xz: vec2<f32>) -> vec3<f32> {
    let n = relief_cells();
    let size = floor(btm_map_size() / 16.0 / n);
    return btm_picture(R_relief, clamp((xz + btm_view.camera) / 16.0 / n + 0.5, vec2<f32>(0.5), size - 0.5)).rgb;
}

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

// How green a colour is: grass, over which the wind goes.
fn green(c: vec3<f32>) -> f32 {
    let g = max(c.g, 0.004);
    return smoothstep(-0.02, 0.07, (g - c.r) / g) * smoothstep(0.08, 0.24, (g - c.b) / g) * smoothstep(0.03, 0.09, g);
}

// The ground's shape, under the sea too, at half the world's size: its normal's x and z, and its height; and how green the
// map is there, of its four pixels the most (land.wgsl). It is drawn when the view has moved.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    var h = relief(at).x;
    for (var i = 0; i < 6; i++) { h = mix(h, relief(vec2<f32>(at.x, at.y + h * 0.5)).x, 0.8); }
    let q = vec2<f32>(at.x, at.y + h * 0.5);
    let d = 11.0;
    let slope = vec2<f32>(relief(q + vec2<f32>(d, 0.0)).y - relief(q - vec2<f32>(d, 0.0)).y, relief(q + vec2<f32>(0.0, d)).y - relief(q - vec2<f32>(0.0, d)).y) / (2.0 * d);
    var grass = 0.0;
    for (var i = 0; i < 4; i++) { grass = max(grass, green(btm_map_colour(map_at(at) + vec2<f32>(f32(i & 1), f32(i >> 1u)) - 0.5))); }
    return vec4<f32>(-slope / sqrt(1.0 + dot(slope, slope)), h, grass);
}
