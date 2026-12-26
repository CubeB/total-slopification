const R_tags: i32 = 0;
const R_shape: i32 = 1;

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

fn part() -> f32 { return 1.0; }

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

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

// What is being built, shown as a hologram. Each is three values: where it may be, from corner to corner; its foot, its top, how much of it
// is built and how strongly it shows; its colour and its unit's number.
// The unit at a pixel. One under something that was drawn later, such as the sparks of the nanolathe, is none's: the lines end there, with an edge.
fn number_at(p: vec2<i32>) -> i32 {
    let at = mid(clamp(p, vec2<i32>(0), px(btm_view.size) - 1));
    return select(0, btm_unit(at), btm_over(at) == 0);
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let area = btm_data(shape * 3);
    return BtmCorner(mix(area.xy, area.zw, side(corner) * 0.5 + 0.5) * part(), btm_data(shape * 3 + 1), btm_data(shape * 3 + 2), vec4<f32>(0.0));
}

// How bright its lines are at a pixel, and how much of that is the bright front, where it is built to.
fn holo_at(p: vec2<i32>, how: vec4<f32>, number: i32) -> vec2<f32> {
    let s = shape_px(p);
    let tall = max(how.y - how.x, 1.0);
    let up = select(0.0, s.z - how.x, s.w == MODEL);
    let over = up - how.z * tall;
    let k = fine();
    var edge = 0.0;
    for (var i = 0; i < 4; i++) {
        let q = p + k * array<vec2<i32>, 4>(vec2<i32>(1, 0), vec2<i32>(0, 1), vec2<i32>(-1, 0), vec2<i32>(0, -1))[i];
        if (number_at(q) != number) {
            edge = 1.0;
        } else if (i < 2) {
            let o = shape_px(q);
            edge = max(edge, 0.75 * max(smoothstep(0.25, 0.5, distance(o.xy, s.xy)), smoothstep(3.5, 6.0, abs(o.z - s.z))));
        }
    }
    let row = map_at(mid(p)).y;
    let line = step(fract((row + btm_view.time * 9.0) / 4.0), 0.27);
    let sweep = bump(fract(row / 90.0 + btm_view.time * 0.55) - 0.5, 0.06);
    // the front is there while it is built; a roof that it goes through at once isn't all of it
    let on = step(0.001, how.z) * step(how.z, 0.999);
    let front = bump(over, 1.7) * on * mix(0.30, 1.0, smoothstep(0.15, 0.5, length(s.xy)));
    let above = smoothstep(-0.5, 0.5, over) * step(how.z, 0.999);
    return vec2<f32>(above * (edge * 0.85 + (line * 0.45 + sweep * 0.9) * 0.30) + (1.0 - above) * edge * 0.10 + front * 1.7, front);
}

// What it adds to the glow, whose picture is half as large as the view.
fn paint(p: BtmPoint) -> vec4<f32> {
    let k = fine();
    let first = vec2<i32>(floor(p.at * 0.5)) * 2 * k;
    let number = i32(p.b.w + 0.5);
    var sum = vec3<f32>(0.0);
    var most = vec3<f32>(0.0);
    for (var j = 0; j < 4; j++) {
        let q = first + k * vec2<i32>(j & 1, j >> 1u) + k / 2;
        let seen = mask_at(q) & 3u;
        if (seen == 0u || number_at(q) != number) { continue; }
        var light = p.b.rgb * holo_at(q, p.a, number).x * p.a.w;
        if (seen == 1u) { light = vec3<f32>(luma(light)) * 0.25; }
        sum += light * 0.25;
        most = max(most, light);
    }
    return vec4<f32>(mix(sum, most, 0.5) * 0.8, 0.0);
}
