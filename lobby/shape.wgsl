const R_floor: i32 = 0;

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

// The one shape is a part of what is drawn on, which has room for more: `part()` of it each way, by how fine the step is to be in this frame.
// `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let c = side(corner) * 0.5 + 0.5;
    return BtmCorner(c * extent() * part(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part()); }

fn part() -> f32 { return on_view(); }

fn extent() -> vec2<f32> { return btm_view.size + 8.0; }

// Whether a pixel shows a model, and not the ground or a flat picture, which faces the viewer.
fn is_model(at: vec2<f32>) -> bool {
    let k = btm_kind(at);
    if (k == BTM_UNIT || k == BTM_WRECK) { return true; }
    if (k == BTM_FEATURE || k == BTM_SHOT || k == BTM_MOD) {
        return distance(btm_normal(at), vec3<f32>(0.0, 0.8944272, 0.4472136)) > 0.012;
    }
    return false;
}

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

// The shape of what each pixel shows (lib/shape.wgsl): a model's as btm has it, and the ground's (floor.wgsl).
fn step_at(at: vec2<f32>) -> vec4<f32> {
    if (is_model(at)) {
        let n = btm_normal(at);
        return vec4<f32>(n.x, n.z, btm_height(at), MODEL);
    }
    let f = btm_picture(R_floor, at);
    if (f.z < btm_view.sea) { return vec4<f32>(0.0, 0.0, btm_view.sea, WATER); }
    return vec4<f32>(f.xyz, GROUND);
}
