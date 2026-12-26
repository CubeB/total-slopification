const R_tone: i32 = 0;
const R_counts: i32 = 1;
const R_shore: i32 = 2;
const SEA: i32 = 1;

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

// The colours of the map's own beaches, and how flat they are; those of its water, and how much it is clear water. Each cell of 16 pixels has
// what the map's picture shows there, if it is of the kind, and else what is around: the cells are made fewer by half again and again, by
// how much each counts, and then the coarse ones fill the finer. The finest are at the left, and the others beside them, one below the other.
// 0: the cells. 1 to 9: half as many. 10 to 18: the finer from the coarser. How much a cell counts is in a picture of its own.
const DOWN = 9;
const LAST = 18;

fn level_size(k: i32) -> vec2<f32> {
    var s = floor(btm_map_size() / tone_step());
    for (var i = 0; i < k; i++) { s = ceil(s / 2.0); }
    return s;
}

fn level_place(k: i32) -> vec2<f32> {
    if (k == 0) { return vec2<f32>(0.0); }
    var y = 0.0;
    for (var i = 1; i < k; i++) { y += level_size(i).y; }
    return vec2<f32>(TONES, y);
}

// The level that a step draws.
fn level_of(step: i32) -> i32 { return select(step, LAST - step, step > DOWN); }

fn chart_part(step: i32) -> vec4<f32> { return vec4<f32>(level_place(level_of(step)), level_size(level_of(step))); }

// The mean of the map's picture over a cell.
fn painted(c: vec2<f32>) -> vec3<f32> {
    let n = tone_step();
    var sum = vec3<f32>(0.0);
    for (var i = 0; i < 256; i++) { sum += btm_map_colour((c + (vec2<f32>(f32(i % 16), f32(i / 16)) + 0.5) / 16.0) * n); }
    return sum / 256.0;
}

fn shore_of(c: vec2<f32>) -> vec2<f32> { return btm_picture_pixel(R_shore, vec2<i32>((c + 0.5) * tone_step() / shore_step())).rg; }

// How much a cell counts as beach and as sea. The painted shore is up to a cell from that of the heights.
fn counts(s: vec2<f32>) -> vec2<f32> {
    if (s.x < 0.0) { return vec2<f32>(select(0.0001, 1.0, s.x >= -80.0 && s.x < -18.0 && s.y > -60.0), 0.0); }
    return vec2<f32>(0.0, pow(min(s.x / 110.0, 1.0), 3.0) + 0.00001);
}

fn own_at(k: i32, c: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_tone, vec2<i32>(level_place(k)) + c); }

fn count_at(k: i32, c: vec2<i32>) -> f32 { return btm_picture_pixel(R_counts, vec2<i32>(level_place(k)) + c)[SEA]; }

fn clear(c: vec3<f32>) -> f32 {
    let most = top_of(c);
    return clamp((c.b - max(c.r, c.g)) / max(most, 0.01) * 5.0, 0.0, 1.0) * clamp((most - 0.07) * 16.0, 0.0, 1.0);
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let step = i32(btm_data(0).x);
    let k = level_of(step);
    let c = vec2<i32>(p.at - level_place(k));
    if (step == 0) {
        let s = shore_of(vec2<f32>(c));
        if (counts(s)[SEA] == 0.0) { return vec4<f32>(0.0); }
        let own = painted(vec2<f32>(c));
        return vec4<f32>(own, select(clamp(1.0 - (-s.y - 10.0) / 34.0, 0.0, 1.0), clear(own), SEA == 1));
    }
    if (step <= DOWN) {
        // of the four, by how much each counts
        let size = vec2<i32>(level_size(k - 1));
        var sum = vec4<f32>(0.0);
        var all_ = 0.0;
        for (var i = 0; i < 4; i++) {
            let q = c * 2 + vec2<i32>(i & 1, i >> 1u);
            if (any(q >= size)) { continue; }
            let w = count_at(k - 1, q);
            sum += own_at(k - 1, q) * w;
            all_ += w;
        }
        return select(vec4<f32>(0.0), sum / max(all_, 1.0e-12), all_ > 0.0);
    }
    // between the four nearest of the coarser cells; what there is of a cell's own is mostly its neighbours' too
    let size = vec2<i32>(level_size(k + 1));
    let at = clamp((vec2<f32>(c) - 0.5) / 2.0, vec2<f32>(0.0), vec2<f32>(size - 1));
    let a = vec2<i32>(at);
    let b = min(a + 1, size - 1);
    let f = fract(at);
    let below = mix(mix(own_at(k + 1, a), own_at(k + 1, vec2<i32>(b.x, a.y)), f.x), mix(own_at(k + 1, vec2<i32>(a.x, b.y)), own_at(k + 1, b), f.x), f.y);
    return mix(below, own_at(k, c), min(count_at(k, c), 1.0) * 0.4);
}
