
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

fn part() -> f32 { return on_view(); }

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

// The shape of the pictures of trees that fall or lie: a round body along the line from the foot to the top, which casts a shadow and takes
// light like a model. Each is three values: its foot in the view, the ground's height there and half its picture's width; the way from its foot
// to its top on the screen, how much longer it is than its picture, and the picture's rows over the foot; the sine and cosine of its lean.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let a = btm_data(shape * 3);
    let b = btm_data(shape * 3 + 1);
    let c = side(corner);
    let along = select(-6.0, b.w * b.z + 4.0, c.x > 0.0);
    return BtmCorner((a.xy + b.xy * along + vec2<f32>(-b.y, b.x) * c.y * a.w) * part(), a, b, btm_data(shape * 3 + 2));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    if (btm_kind(at) != BTM_FEATURE || is_model(at)) { return vec4<f32>(0.0); }
    let to = p.b.xy;
    let half = p.a.w;
    let d = at - p.a.xy;
    let row = max(dot(d, to) / p.b.z, 0.0);
    let turned = clamp((d.y * to.x - d.x * to.y) / half, -0.95, 0.95);
    let round_ = sqrt(1.0 - turned * turned);
    // upright it faces south as much as up
    let n = normalize(vec3<f32>(-to.y * turned, round_ * (0.5 + 0.5 * p.c.x), to.x * turned + round_ * 0.5 * p.c.y));
    // the view shows heights at half their size
    return vec4<f32>(n.x, n.z, p.a.z + half * 0.6 * round_ * p.c.x + 2.0 * p.c.y * row, MODEL);
}
