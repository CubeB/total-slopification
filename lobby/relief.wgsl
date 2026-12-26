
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

// The one shape covers a part of a picture of a fixed size, whose places are its pixels. The script says which step of the work it is.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let part = chart_part(i32(btm_data(0).x));
    return BtmCorner(part.xy + (side(corner) * 0.5 + 0.5) * part.zw, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

// How many cells of the ground a texel of its picture is: one, or some in a very large map.
const RELIEF = 1024.0;
fn relief_cells() -> f32 { let s = btm_map_size() / 16.0; return ceil(max(s.x, s.y) / RELIEF); }

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

// The ground as the lights take it: for each cell its height, the mean around it, and how much of the sun is there past the hills.
fn chart_part(step: i32) -> vec4<f32> { return vec4<f32>(0.0, 0.0, floor(btm_map_size() / 16.0 / relief_cells())); }

fn cell_height(c: vec2<f32>) -> f32 { return btm_map_height(clamp(c, vec2<f32>(0.0), btm_map_size() / 16.0 - 1.0) * 16.0); }

fn paint(p: BtmPoint) -> vec4<f32> {
    let n = relief_cells();
    let c = floor(p.at) * n;
    let own = cell_height(c);
    var sum = 0.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            sum += cell_height(c + vec2<f32>(f32(i), f32(j)) * n) * f32((2 - abs(i)) * (2 - abs(j)));
        }
    }
    var sun = 1.0;
    for (var k = 1; k < 16; k++) {
        let t = f32(k) * 12.0;
        let up = max(own, btm_view.sea) + t * SUN.y;
        if (up > 255.0) { break; }
        let over = cell_height(c + t * SUN.xz / 16.0) - up;
        sun = min(sun, 1.0 - clamp((over + 2.0) / (6.0 + t * 0.12), 0.0, 1.0));
    }
    return vec4<f32>(own, sum / 16.0, sun, 1.0);
}
