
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

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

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

// Where a shadow may be, in blocks of 16 pixels: for each thing of the field a rectangle from it, away from the sun, to where its shadow
// ends, and how high it is: a tree that leans both stands and flies (cast.wgsl). The third value of what is sent beside a thing is how high it is over the ground there.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    var a = vec4<f32>(0.0);
    var b = vec4<f32>(0.0);
    if (shape < things()) {
        a = btm_data(shape * 2);
        b = btm_data(shape * 2 + 1);
    } else {
        let s = piece_at(shape - things());
        if (s.w == 0.0) { return BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0)); }
        a = vec4<f32>(s.xyz, 0.0);
        b = vec4<f32>(0.0, s.w % 2.0, 0.0, s.z - btm_map_height(s.xy + btm_view.camera));
    }
    let top = a.z + a.w;
    let fall = clamp(b.w, 0.0, 400.0) + 24.0;
    let from_ = vec2<f32>(a.x, a.y - top * 0.5);
    let to = vec2<f32>(a.x - SUN.x * fall, a.y - SUN.z * fall - (top - fall) * 0.5);
    let along = normalize(to - from_ + vec2<f32>(0.001, 0.0));
    let across = vec2<f32>(-along.y, along.x);
    let wide = b.x + a.w * 0.25 + 28.0;
    let c = side(corner);
    let end = select(from_ - along * wide, to + along * wide, c.x > 0.0);
    return BtmCorner(end + across * c.y * wide, vec4<f32>(1.0, select(as_top(top + 4.0), 0.0, b.y == 1.0), select(0.0, as_top(top + 4.0), b.y != 0.0 || a.z - 4.0 < btm_view.sea), 0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return p.a; }
