const R_tags: i32 = 0;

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

// Lists as the scripts give them, a call after the other, each a column for each argument. The value 0 is the view's corner in the
// frame, the number of calls and that of the lamps, which are at the end; then come the calls: their first shape, how many, the value
// at which the columns start, and a number of the call's own.
struct Row { n: i32, i: i32, start: i32, kind: f32 }

fn row_of(shape: i32) -> Row {
    let calls = i32(btm_data(0).z);
    for (var k = 1; k <= calls; k++) {
        let c = btm_data(k);
        if (shape < i32(c.x + c.y)) { return Row(i32(c.y), shape - i32(c.x), i32(c.z), c.w); }
    }
    return Row(1, 0, 0, 0.0);
}

fn col(r: Row, k: i32) -> f32 { return btm_data(r.start + k * ((r.n + 3) / 4) + r.i / 4)[r.i % 4]; }

fn beside(r: Row, by: i32) -> Row { return Row(r.n, r.i + by, r.start, r.kind); }

fn frame() -> vec2<f32> { return btm_data(0).xy; }

// The things from the lowest up: the order is a list of its own, which starts at the value that the first one names last.
fn thing_of(shape: i32) -> i32 { return i32(btm_data(i32(btm_data(0).w) + shape / 4)[shape % 4]); }

// Cartridge cases: flat pictures that face the eye, each seen from its side, over the picture and the wreckage. Columns: x, y, height,
// length, angle, red, green, blue, thickness as a part of the length, alpha. A corner has its place on the case, along it to its mouth and
// across it, half the length and half the thickness; the colour and alpha; the way it points, and the height.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(thing_of(shape));
    let long = max(col(r, 3), 0.0);
    let angle = col(r, 4);
    let along = vec2<f32>(cos(angle), sin(angle));
    // a small one is still seen
    let size = vec2<f32>(long * 0.5, max(long * clamp(col(r, 8), 0.0, 1.0) * 0.5, 0.75));
    let p = side(corner) * size;
    let at = vec2<f32>(col(r, 0), col(r, 1)) - frame() + along * p.x + vec2<f32>(-along.y, along.x) * p.y;
    return BtmCorner(at * part(), vec4<f32>(p, size), vec4<f32>(col(r, 5), col(r, 6), col(r, 7), clamp(col(r, 9), 0.0, 1.0)), vec4<f32>(along, col(r, 2), 0.0));
}

// Along it from its base, how far across it (its edges are at -1 and 1), and whether it is in the groove.
fn case_outline(p: BtmPoint) -> vec3<f32> {
    let size = p.a.zw;
    let long = size.x * 2.0;
    let x = p.a.x + size.x;
    let slim = 1.0 - smoothstep(0.30, 0.42, size.y / size.x);
    // the rim, the groove above it, the body and the neck, which a thick one hardly has: that is a gun's
    let rim = max(0.08 * long, 1.0);
    let groove = x >= rim && x < rim + 0.06 * long;
    var half = mix(0.90, 0.82, x / long) - mix(0.04, 0.26, slim) * smoothstep(0.66, 0.78, x / long);
    half = select(select(half, 0.80, groove), 1.0, x < rim);
    return vec3<f32>(x, p.a.y / max(half * size.y, 0.75), select(0.0, 1.0, groove));
}

// What takes effects and what gives light, as tags.wgsl puts it down: how well a pixel is seen (0 to 2), 4 where it is the terrain's own,
// 8 where it gives light, 16 for a beam, 32 where it is a model, 64 for a picture of an explosion, a flame or a shell, 128 where explosions throw so much light that nothing shows on it.
fn mask_at(p: vec2<i32>) -> u32 {
    if (any(p < vec2<i32>(0)) || any(p >= px(btm_view.size))) { return 0u; }
    return u32(btm_picture_pixel(R_tags, p).r * 255.0 + 0.5);
}

// Whether any of the pixels from `p` on gives light, in a square of `side` of them each way, an even number. The third number of the tags is 1
// where one does, and a read between four pixels has a share of each.
fn any_gives(p: vec2<i32>, side: i32) -> bool {
    let n = side / 2;
    for (var i = 0; i < n * n; i++) {
        let q = vec2<f32>(p + 2 * vec2<i32>(i % n, i / n)) + 1.0;
        if (btm_picture(R_tags, q / btm_view.scale).b > 0.0) { return true; }
    }
    return false;
}

// What a pixel shows, and how it faces (lib/seen.wgsl).
fn shown_at(p: vec2<i32>) -> f32 { return round(btm_picture_pixel(R_tags, p).g * 255.0); }

fn ground_at(p: vec2<i32>) -> bool {
    let m = mask_at(p);
    return (m & 4u) != 0u && (m & 3u) != 0u;
}

// The terrain's own pixel, with most of its neighbours the terrain's too.
fn is_ground(p: vec2<i32>) -> bool {
    if (!ground_at(p)) { return false; }
    let k = fine();
    return u32(ground_at(p + vec2<i32>(k, 0))) + u32(ground_at(p - vec2<i32>(k, 0)))
        + u32(ground_at(p + vec2<i32>(0, k))) + u32(ground_at(p - vec2<i32>(0, k))) >= 2u;
}

// Whether a pixel shows a model, and not the ground or a flat picture, which faces the viewer.
fn is_model(at: vec2<f32>) -> bool {
    let k = btm_kind(at);
    if (k == BTM_UNIT || k == BTM_WRECK) { return true; }
    if (k == BTM_FEATURE || k == BTM_SHOT || k == BTM_MOD) {
        return distance(btm_normal(at), vec3<f32>(0.0, 0.8944272, 0.4472136)) > 0.012;
    }
    return false;
}

// Whether a picture of an explosion hides what flies at a pixel: how far off either is isn't known, so the explosion is the nearer one.
// Most of the pixels around are to be its own: those spread along its edge hide nothing, and a gap in it shows nothing.
fn in_blast(p: vec2<i32>) -> bool {
    var n = 0u;
    for (var i = 0; i < 9; i++) { n += (mask_at(p + vec2<i32>(i % 3 - 1, i / 3 - 1) * fine()) >> 6u) & 1u; }
    return n > 4u;
}

// How well what flies at the height `h` is seen at a pixel: 0 behind a model that is higher there, which is nearer to the eye.
fn flying_seen(p: vec2<i32>, h: f32) -> u32 {
    let tag = mask_at(p);
    let seen = tag & 3u;
    if (seen == 0u || (tag & 128u) != 0u || in_blast(p)) { return 0u; }
    let at = mid(p);
    return select(seen, 0u, btm_height(at) > h + 2.0 && is_model(at));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let long = p.a.z * 2.0;
    let o = case_outline(p);
    let v = o.y;
    if (abs(v) > 1.0) { return vec4<f32>(0.0); }
    let seen = flying_seen(px(p.at / part()), p.c.z);
    if (seen == 0u) { return vec4<f32>(0.0); }
    // round, of polished metal: a bright line along it, on the side of the light
    let n = vec3<f32>(vec2<f32>(-p.c.y, p.c.x) * v, sqrt(1.0 - v * v));
    let light = normalize(vec3<f32>(-0.55, -0.60, 0.75));
    let shine = pow(max(dot(n, normalize(light + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 14.0);
    var c = p.b.rgb * (0.18 + 0.85 * max(dot(n, light), 0.0)) + vec3<f32>(1.0, 0.93, 0.72) * 0.7 * shine;
    if (o.z != 0.0) { c *= 0.5; }
    // the open mouth
    if (long - o.x < max(0.10 * long, 1.0) * sqrt(1.0 - 0.8 * v * v)) { c = p.b.rgb * 0.10; }
    if (seen == 1u) { c = vec3<f32>(luma(c) * 0.45); }
    return vec4<f32>(c, p.b.w);
}
