const R_noise: i32 = 0;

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

fn noise(p: vec2<f32>) -> vec4<f32> { return btm_picture(R_noise, p * 256.0); }

// Pieces of the boats' wakes, added to the water's height; of the foam the most counts. Columns: ax, ay, bx, by, half width at a and b, height
// at a and b, foam at a and b, how far along the wake a and b are from the boat. Pieces of which each begins where the one before it ends are
// one ribbon, which goes round its bends in a curve and is no wider on the inner side of one than there is room. A piece is up to six
// rectangles. A corner has: across from -1 to 1, along, half the width; the height and the foam.
const STEPS = 6;

struct Piece { a: vec2<f32>, b: vec2<f32>, way: vec2<f32>, long: f32 }

fn piece(r: Row) -> Piece {
    let a = vec2<f32>(col(r, 0), col(r, 1));
    let b = vec2<f32>(col(r, 2), col(r, 3));
    let l = distance(a, b);
    return Piece(a, b, select(vec2<f32>(0.0), (b - a) / max(l, 0.0001), l > 0.001), l);
}

fn before(r: Row) -> bool { return r.i > 0 && col(beside(r, -1), 2) == col(r, 0) && col(beside(r, -1), 3) == col(r, 1); }
fn after(r: Row) -> bool { return r.i + 1 < r.n && col(beside(r, 1), 0) == col(r, 2) && col(beside(r, 1), 1) == col(r, 3); }

// How far a way turns into the next, in radians, above 0 to the right.
fn turn(p: vec2<f32>, q: vec2<f32>) -> f32 { return atan2(p.x * q.y - p.y * q.x, dot(p, q)); }

// The curve's way where two pieces meet, as far as each is long: the shorter says more.
fn lean(p: Piece, q: Piece) -> vec2<f32> { return mix(p.way, q.way, p.long / max(p.long + q.long, 0.001)); }

// A place `far` along the wake from a place on a piece, over the next pieces.
fn along_from(r: Row, at: vec2<f32>, far: f32, on: bool) -> vec2<f32> {
    var here = at;
    var left = far;
    var row = r;
    for (var i = 0; i < 5; i++) {
        let p = piece(row);
        let end = select(p.a, p.b, on);
        let l = distance(end, here);
        if (l >= left) { return here + (end - here) / max(l, 0.0001) * left; }
        here = end;
        left -= l;
        if (on) {
            if (!after(row)) { return here; }
            row = beside(row, 1);
        } else {
            if (!before(row)) { return here; }
            row = beside(row, -1);
        }
    }
    return here;
}

// The room on the inner side of the bends near by, on the left and on the right: as wide as the inner end still goes ahead.
fn room(r: Row, at: vec2<f32>, reach: f32) -> vec2<f32> {
    var most = vec2<f32>(1.0e6);
    for (var i = -3; i <= 3; i++) {
        let q = beside(r, i);
        if (q.i < 0 || q.i >= q.n || !before(q)) { continue; }
        let p = piece(beside(q, -1));
        let o = piece(q);
        let a = turn(p.way, o.way);
        if (abs(a) < 0.0001) { continue; }
        let on = max(0.5 * (p.long + o.long), 2.0 * reach);
        let k = select(0, 1, a > 0.0);
        most[k] = min(most[k], 0.8 * on / abs(a) + 0.5 * distance(at, q_place(q)));
    }
    return most;
}

fn q_place(r: Row) -> vec2<f32> { return vec2<f32>(col(r, 0), col(r, 1)); }

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let own = piece(r);
    var p = own;
    var q = own;
    if (before(r)) { p = piece(beside(r, -1)); }
    if (after(r)) { q = piece(beside(r, 1)); }
    let bends = abs(turn(p.way, own.way)) + abs(turn(own.way, q.way));
    let steps = i32(clamp(ceil(bends / 0.16), 1.0, f32(STEPS)));
    let k = corner / 6;
    if (k >= steps) { return BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0)); }
    let c = side(corner);
    let t = f32(k + select(0, 1, c.x > 0.0)) / f32(steps);
    let m = lean(p, own) * own.long;
    let n = lean(own, q) * own.long;
    let at = own.a + t * (m + t * (3.0 * (own.b - own.a) - 2.0 * m - n + t * (2.0 * (own.a - own.b) + m + n)));
    let half = mix(col(r, 4), col(r, 5), t);
    // The way there is taken over a stretch as long as half the ribbon is wide, as places in whole pixels turn at every joint.
    let reach = clamp(half * 0.5, 3.0, 24.0);
    let d = along_from(r, at, reach, true) - along_from(r, at, reach, false);
    let way = select(own.way, d / max(length(d), 0.0001), length(d) > 0.001);
    let wide = min(half, room(r, at, reach)[select(0, 1, c.y > 0.0)]) * c.y;
    let place = at + vec2<f32>(-way.y, way.x) * wide - frame();
    return BtmCorner(place * grid(), vec4<f32>(c.y, mix(col(r, 10), col(r, 11), t), half, 0.0), vec4<f32>(mix(col(r, 6), col(r, 7), t), mix(col(r, 8), col(r, 9), t), 0.0, 0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let v = abs(p.a.x);
    let along = p.a.y;
    let half = max(p.a.z, 1.0);
    let m = map_at(p.at / grid());
    // the noise is the map's, so that the water stays where the boat left it
    let n = noise(m / 150.0);
    let fine = noise(m / 58.0 + n.zw * 0.10);
    // of three sizes that share no rhythm, and turned from the ways that boats mostly go
    let turned = vec2<f32>(0.80 * m.x - 0.60 * m.y, 0.60 * m.x + 0.80 * m.y);
    let broad = noise(turned / 610.0);
    let clumps = noise(turned.yx / 233.0 + broad.xy * 0.35);
    let left = p.b.y;
    if (p.b.x <= 0.0) {
        // Churned water: dense behind the boat, then holes in it, then patches that thin out.
        let edge = v + (clumps.x - 0.5) * 0.75 + (fine.y - 0.5) * 0.75;
        let body = (1.0 - smoothstep(0.22, 0.85, edge)) * (1.0 - smoothstep(0.85, 1.0, v));
        let grain = fine.w * 0.52 + clumps.y * 0.28 + broad.z * 0.20;
        let holes = smoothstep(0.66 - left * 0.36, 0.92 - left * 0.34, grain + 0.06);
        return vec4<f32>((fine.z - 0.5) * 1.6 * body * left, 0.0, 0.0, body * holes * (0.25 + 0.75 * left));
    }
    // The V of a whole boat: two soft arms near its edges, each a row of short crests that lie across it, and faint waves between them.
    let x = v * half;
    let wide = clamp(half * 0.17, 1.4, 8.0);
    let at = max(half - wide * 2.1, 0.0) + (n.x - 0.5) * wide * 1.5;
    // steeper on the outside
    let off = (x - at) / wide;
    let arm = exp(-off * off * select(0.45, 1.3, off > 0.0));
    let pitch = 7.0 + min(half, 60.0) * 0.12;
    let crest = 0.5 + 0.5 * cos((along * 0.62 - x * 0.9) * TAU / pitch + (n.z - 0.5) * 5.0);
    let broken = arm * (0.30 + 0.70 * crest) * (0.55 + 0.75 * smoothstep(0.30, 0.70, n.y));
    let bow = along + v * v * half * 0.7 + (n.z - 0.5) * 22.0;
    let across = cos(bow * TAU / (pitch * 1.9)) * max(1.0 - v * v * 1.7, 0.0) * 0.20 * smoothstep(0.35, 0.65, n.w);
    let rim = 1.0 - smoothstep(0.88, 1.0, v);
    let height = p.b.x * (broken * 1.25 - 0.22 * bump(v, 0.45) + across) * rim * min(1.2 + half * 0.16, 4.2);
    let flecks = smoothstep(0.80 - left * 0.70, 1.10 - left * 0.60, fine.w * 0.45 + n.y * 0.25 + crest * 0.30 + 0.10);
    return vec4<f32>(height, 0.0, 0.0, left * arm * flecks * rim);
}
