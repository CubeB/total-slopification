const R_shore: i32 = 0;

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

// How many pixels of the map a texel of the shore's picture is, and how many there are.
const SHORE = 2048.0;
fn shore_step() -> f32 {
    let m = btm_map_size();
    for (var s = 4.0; s < 16.0; s *= 2.0) {
        if (max(m.x, m.y) / s <= SHORE && floor(m.x / s) * floor(m.y / s) <= 6000000.0) { return s; }
    }
    return 16.0;
}

// The same for a texel of the open water's, and of the colours of beach and sea.
const OPEN = 512.0;
fn open_step() -> f32 { let m = btm_map_size(); return 32.0 * ceil(max(m.x, m.y) / 32.0 / OPEN); }
const TONES = 512.0;
fn tone_step() -> f32 { let m = btm_map_size(); return 16.0 * ceil(max(m.x, m.y) / 16.0 / TONES); }

// The distance to the shore, in steps, one a frame. 0: how far the land in front of a pixel is over the line of sight to the sea there.
// 1: the crossings of the shore between neighbours. 2 to 9: each takes the nearest that its neighbours know, 128 texels off, then half as
// far, and so on. 10: once more from those next to it. 11: the distance, above 0 in the water, and the depth. Until then the last numbers
// are how far it is to the nearest crossing, -1 when there is none and -2 when there is, and what step 0 gave.
const LAST = 11;
const FAR = 400.0;

fn chart_part(step: i32) -> vec4<f32> { return vec4<f32>(0.0, 0.0, size_of()); }

fn size_of() -> vec2<f32> { return floor(btm_map_size() / shore_step()); }

// The sight goes down the map from the point of the sea in this row, 2 up for each pixel: land that crosses it hides the water.
fn over_at(c: vec2<f32>) -> f32 {
    let s = shore_step();
    let x = (c.x + 0.5) * s;
    let rows = size_of().y + floor(128.0 / s);
    var most = -1.0e6;
    for (var k = 0.0; k * 2.0 * s <= 255.0; k += 1.0) {
        if (c.y + k >= rows) { break; }
        let z = (c.y + k + 0.5) * s + btm_view.sea / 2.0;
        most = max(most, btm_map_height(vec2<f32>(x, z)) - btm_view.sea - 2.0 * s * k);
    }
    return most;
}

fn known(c: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shore, c); }

fn paint(p: BtmPoint) -> vec4<f32> {
    let step = i32(btm_data(0).x);
    let c = vec2<i32>(p.at);
    if (step == 0) { return vec4<f32>(0.0, 0.0, -1.0, over_at(floor(p.at))); }
    let own = known(c);
    let size = vec2<i32>(size_of());
    var best = own;
    if (step == 1) {
        for (var i = 0; i < 4; i++) {
            let d = array<vec2<i32>, 4>(vec2<i32>(1, 0), vec2<i32>(0, 1), vec2<i32>(-1, 0), vec2<i32>(0, -1))[i];
            if (any(c + d < vec2<i32>(0)) || any(c + d >= size)) { continue; }
            let there = known(c + d).a;
            if ((own.a < 0.0) == (there < 0.0)) { continue; }
            let off = vec2<f32>(d) * clamp(own.a / (own.a - there), 0.0, 1.0);
            if (best.b > -1.5 || length(off) < length(best.xy)) { best = vec4<f32>(off, -2.0, own.a); }
        }
        return best;
    }
    if (step < LAST) {
        let far = select(1, 128 >> u32(step - 2), step < 10);
        for (var i = 0; i < 9; i++) {
            let d = (vec2<i32>(i % 3, i / 3) - 1) * far;
            if (i == 4 || any(c + d < vec2<i32>(0)) || any(c + d >= size)) { continue; }
            let there = known(c + d);
            if (there.b > -1.5) { continue; }
            let off = there.xy + vec2<f32>(d);
            if (best.b > -1.5 || dot(off, off) < dot(best.xy, best.xy)) { best = vec4<f32>(off, -2.0, own.a); }
        }
        return best;
    }
    let d = select(FAR, min(length(own.xy) * shore_step(), FAR), own.b < -1.5);
    return vec4<f32>(select(-d, d, own.a < 0.0), -own.a, 1.0, own.a);
}
