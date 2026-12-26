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

// Shapes are the parts of the view that have water or its coast, which are the last values of what is sent: `part()` of what is drawn on, which has
// room for more, by how fine the step is to be in this frame. `step_at` gives the four numbers of a place.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let area = btm_data(btm_count() - btm_shapes() + shape);
    return BtmCorner((area.xy + (side(corner) * 0.5 + 0.5) * area.zw) * part(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part()); }

fn part() -> f32 { return 1.0; }

fn extent() -> vec2<f32> { return btm_view.size + 8.0; }

// What the script asks for in this frame, alike for all steps (lua/04_shaders.lua, `params`).
struct Water { caustics: f32, cell: f32, surf: f32, reach: f32 }
fn water_of() -> Water { let v = btm_data(0); return Water(v.x, v.y, v.z, v.w); }
// how much of the coast is drawn as clear shallows
fn shallows() -> f32 { return btm_data(1).x; }
fn water_drawn() -> bool { return btm_data(1).y != 0.0; }
fn has_map() -> bool { return btm_data(1).z != 0.0; }
// how low the lowest top of what flies is
fn lowest_flying() -> f32 { return btm_data(1).w; }
// strength, softness, whether the sun casts them and the lights do
fn shadow() -> vec4<f32> { return btm_data(2); }
// strength, 1 / levels, lights or not, rings or hot air or not
fn glow() -> vec4<f32> { return btm_data(3); }
// flares, whole pixels, marks, smoke
fn has() -> vec4<f32> { return btm_data(4); }
// how much longer the steps to a light are, whether the water has all of its detail, whether the view shakes (last.wgsl), how crowded with lights
fn work() -> vec4<f32> { return btm_data(5); }
fn grade() -> vec4<f32> { return btm_data(6); }
fn flash() -> vec4<f32> { return btm_data(7); }
// the ways of two winds that are blended; how much of the second, the strength, the time, whether there are gusts
fn winds() -> vec4<f32> { return btm_data(8); }
fn how_windy() -> vec4<f32> { return btm_data(9); }
// stains, wind or gusts, how crowded with rings, the beams that follow
fn also() -> vec4<f32> { return btm_data(10); }
// how many numbers of light and shade there are to a pixel of the world, each way, but no more than the picture has pixels; and how many of the
// world's pixels there are to one of the waves, each way
fn dense() -> f32 { return min(btm_data(11).x, finest()); }
// how many explosions throw light: they come after the beams
fn thrown() -> i32 { return i32(btm_data(11).z); }
fn waves_wide() -> f32 { return max(btm_data(11).y, 1.0 / grid()); }
// the side of the caustics' tile
fn web_wide() -> f32 { return btm_data(11).w; }
const BEAMS = 12;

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

// The terrain's colours around each pixel of the world, by which the water calms the grain that is painted on it (water.wgsl): an eighth of
// their sum, and an eighth of how many there are.
const BESIDE = array<vec2<i32>, 8>(vec2<i32>(1, 0), vec2<i32>(-1, 0), vec2<i32>(0, 1), vec2<i32>(0, -1),
    vec2<i32>(2, 2), vec2<i32>(-2, 2), vec2<i32>(2, -2), vec2<i32>(-2, -2));

fn step_at(at: vec2<f32>) -> vec4<f32> {
    var by = BESIDE;
    let p = px(at);
    var sum = vec4<f32>(0.0);
    if ((mask_at(p) & 4u) == 0u) { return sum; }
    for (var i = 0; i < select(4, 8, work().y != 0.0); i++) {
        let q = p + fine() * by[i];
        if (ground_at(q)) { sum += vec4<f32>(btm_world(mid(q)), 1.0); }
    }
    return sum / 8.0;
}
