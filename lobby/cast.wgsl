const R_shape: i32 = 0;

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

// The last value of the list of things: where places are looked at for flying pieces, how far these are from each other, and how many a row has.
fn things() -> i32 { return (btm_count() - 1) / 2; }
fn pieces_from() -> vec4<f32> { return btm_data(btm_count() - 1); }

// The piece that shows at one of these places: where it is on the map from the view's corner, its height, and 1 when it flies, 2 when it is at
// the ground; 0 when there is none. Of its height a little is its own.
fn piece_at(i: i32) -> vec4<f32> {
    let from_ = pieces_from();
    let columns = max(i32(from_.w), 1);
    let at = from_.xy + (vec2<f32>(f32(i % columns), f32(i / columns)) + 0.5) * from_.z;
    if (btm_kind(at) != BTM_WRECK) { return vec4<f32>(0.0); }
    let h = btm_height(at);
    let place = vec2<f32>(at.x, at.y + h * 0.5);
    let ground = max(btm_map_height(place + btm_view.camera), btm_view.sea);
    return vec4<f32>(place, h, select(2.0, 1.0, h - 6.0 > ground + 14.0));
}

// The field of what casts shadows, over the map from the view's corner on: a texel is two pixels, or more in a very large view.
const CAST = vec2<f32>(1536.0, 1024.0);
const BEYOND = 256.0;
fn cast_texel() -> f32 {
    let s = (btm_view.size + vec2<f32>(0.0, BEYOND)) / CAST;
    return max(2.0, 2.0 * ceil(max(s.x, s.y) / 2.0));
}
// Two heights in a byte each, for blocks of the view: the highest of what stands there and of what flies, no lower than they are.
const HIGH = 1020.0;
fn as_top(h: f32) -> f32 { return ceil(clamp(h, 0.0, HIGH) / 4.0) / 255.0; }
fn tops_of(c: vec4<f32>) -> vec2<f32> { return round(c.gb * 255.0) * 4.0; }
fn cast_reach() -> vec2<f32> { return btm_view.size + vec2<f32>(0.0, BEYOND); }

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

// The models as things on the map, seen from above, to cast shadows. Each thing is a rectangle about its place, and a texel of it looks for
// the thing's pixels that stand on that point of the map: those in the column of the screen above it, each as high as it is far up.
// A thing is two values: its point (x, z) on the map from the view's corner, its foot and how high it is; half its width, whether it flies
// (or dives) or is a tree that leans, the unit's number.
//
// Pieces of units that broke up fly, and no script knows where. So the shapes after the things are places of the view where some may be, and
// each that shows one stands for itself (lib/pieces.wgsl).
fn corner(shape: i32, corner: i32) -> BtmCorner {
    if (shape >= things()) {
        let s = piece_at(shape - things());
        if (s.w == 0.0) { return BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0)); }
        let wide = ceil(pieces_from().z / cast_texel());
        let to = floor(s.xy / cast_texel()) + (side(corner) * 0.5 + 0.5) * wide;
        return BtmCorner(to, select(vec4<f32>(1.0, s.z, 0.0, 0.0), vec4<f32>(0.0, 0.0, 1.0, s.z), s.w == FLIES), vec4<f32>(0.0, PIECE, 0.0, 0.0), vec4<f32>(0.0));
    }
    let a = btm_data(shape * 2);
    let b = btm_data(shape * 2 + 1);
    return BtmCorner((a.xy + side(corner) * (b.x + 2.0)) / cast_texel(), a, b, vec4<f32>(0.0));
}

const FLIES = 1.0;
const LEANS = 2.0;
const PIECE = 3.0;

// Whether a point of a tree that leans hangs over the ground. What stands is seen down to its foot from there: in the blocks of 16 pixels
// around, two to each side, one up and three down, its lower parts show, each in its share of the way to the foot. Where the lowest of them
// is well over the ground, the point is taken for something that flies: but not where another thing stands in these blocks that is seen from
// the ground up to there, as nothing tells the two apart.
fn hangs(own: i32, at: vec2<f32>, top: f32, foot: vec3<f32>) -> bool {
    let block = floor(at / 16.0);
    let first = (block - vec2<f32>(2.0, 1.0)) * 16.0;
    let last = (block + vec2<f32>(3.0, 4.0)) * 16.0;
    let way = at - foot.xy;
    let to = clamp(foot.xy, first, last) - foot.xy;
    let share = max(select(0.0, to.x / way.x, abs(way.x) > 1.0), select(0.0, to.y / way.y, abs(way.y) > 1.0));
    let low = foot.z + clamp(share, 0.0, 1.0) * (top - foot.z);
    let over = max(foot.z, btm_view.sea) + 14.0;
    if (floor(low / 8.0) * 8.0 <= over) { return false; }
    for (var i = 0; i < things(); i++) {
        let o = btm_data(i * 2);
        if (i != own && all(o.xy >= first) && all(o.xy < last) && o.z <= over && o.z + o.w + 16.0 >= low) { return false; }
    }
    return true;
}

fn paint(p: BtmPoint) -> vec4<f32> {
    if (p.b.y == PIECE) { return p.a; }
    let t = cast_texel();
    let at = floor(p.at) * t;
    let foot = p.a.z;
    let high = p.a.w;
    let first = at.y - (foot + high) * 0.5 - 1.0;
    let rows = min(i32(high * 0.5 + t) + 2, 140);
    var top = 0.0;
    // (from the top down: once a row has some of the thing, only the two after it can have more)
    var last = rows * 2;
    for (var i = 0; i < last; i++) {
        let place = vec2<f32>(at.x + (f32(i & 1) + 0.5) * t * 0.5, floor(first) + f32(i / 2) + 0.5);
        let s = shape_px(px(place));
        if (s.w != MODEL || any(place < vec2<f32>(0.0)) || any(place > btm_view.size)) { continue; }
        let z = place.y + s.z * 0.5;
        if (z >= at.y - 0.5 && z < at.y + t + 0.5 && s.z >= foot - 4.0 && s.z <= foot + high + 4.0) {
            if (top <= 0.0) { last = min(last, (i | 1) + 5); }
            top = max(top, s.z);
        }
    }
    if (top <= 0.0) { return vec4<f32>(0.0); }
    // what is under water is seen from above only too, and the bed is far below it
    if (p.b.y == FLIES || top < btm_view.sea || p.b.y == LEANS && hangs(p.shape, at, top, p.a.xyz)) { return vec4<f32>(0.0, 0.0, 1.0, top); }
    return vec4<f32>(1.0, top, 0.0, 0.0);
}
