const R_shape: i32 = 0;
const R_lit: i32 = 1;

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

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

fn normal_of(s: vec4<f32>) -> vec3<f32> { return vec3<f32>(s.x, sqrt(max(1.0 - s.x * s.x - s.y * s.y, 0.0)), s.y); }

fn point_of(at: vec2<f32>, h: f32) -> vec3<f32> { return vec3<f32>(at.x, h, at.y + h * 0.5); }

const SUN = vec3<f32>(-0.8, 1.0, 0.25);
// The way to the eye: the points that show in one pixel are along it.
const EYE = vec3<f32>(0.0, 0.8944272, 0.4472136);

// The lights. Each is two values: its place, height and radius; its colour, and from 1 to 4 when it casts shadows. A corner has its place on
// the map's axes and its radius, and the second value. They are drawn in a part of the picture, by how fine they are to be in this frame.
fn part() -> f32 { return dense(); }

// A light is as large as what gives it: one at the ground is a ball that stands out of it. Its corner, by how far that is from the middle.
fn lamp(light: i32) -> vec4<f32> { let at = btm_data(light * 2); return vec4<f32>(at.x, at.z + 5.0 + at.w * 0.10, at.y + at.z * 0.5, at.w); }

// How much falls on the surface at a pixel, and how much it throws back like a mirror, with no shadow in the way.
fn lit_by(s: vec4<f32>, to: vec3<f32>, radius: f32) -> vec2<f32> {
    let far = length(to);
    let x = max(1.0 - far / max(radius, 1.0), 0.0);
    if (x <= 0.0) { return vec2<f32>(0.0); }
    let way = to / max(far, 0.01);
    let n = normal_of(s);
    let turned = dot(n, way);
    // it ends softly, and its middle is more than a flat disc when many are laid over each other
    var falls = x * x * (0.4 + 0.6 * x);
    var shine = 0.0;
    let mid = max(dot(n, normalize(way + EYE)), 0.0);
    if (s.w == MODEL) {
        falls *= max((turned + 0.06) / 1.06, 0.0) * 1.25;
        shine = (pow(mid, 26.0) + 0.25 * pow(mid, 6.0)) * smoothstep(0.0, 0.2, turned) * x;
    } else if (s.w == WATER) {
        falls *= max((turned + 0.6) / 1.6, 0.0);
        shine = pow(mid, 60.0) * x * 0.5;
    } else {
        falls *= max((turned + 0.25) / 1.25, 0.0) * 1.1;
    }
    return vec2<f32>(falls, shine);
}

// Each shape is one light, over all that it reaches.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let at = btm_data(shape * 2);
    let up = 5.0 + at.w * 0.10;
    // a ball's picture is a little higher than wide, as a row is half a step up
    let off = side(corner) * vec2<f32>(1.0, 1.12) * at.w - vec2<f32>(0.0, up * 0.5);
    return BtmCorner((at.xy + off) * part(), lamp(shape), btm_data(shape * 2 + 1), vec4<f32>(0.0));
}

// The lights' own numbers of the frame, the last two of their list: how many numbers of light there are to a pixel of the world, each way, how
// low the lowest top of what flies is, and the highest of what stands and of what flies; the shadows' strength and softness, and how much longer the steps are.
fn dense() -> f32 { return min(btm_data(btm_count() - 2).x, finest()); }
fn shadow_strong() -> f32 { return btm_data(btm_count() - 1).x; }
fn shadow_soft() -> f32 { return btm_data(btm_count() - 1).y; }
fn lowest_flying() -> f32 { return btm_data(btm_count() - 2).y; }
fn tops() -> vec2<f32> { return btm_data(btm_count() - 2).zw; }
fn work() -> vec4<f32> { let v = btm_data(btm_count() - 1); return vec4<f32>(v.z, 1.0, 0.0, 0.0); }

// What each light gives a place, by the pixel of the view there, and how brightly it is thrown back.
fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    let s = shape_px(px(at));
    var v = lit_by(s, p.a.xyz - point_of(at, s.z), p.a.w);
    let own = i32(p.b.w + 0.5);
    if (own > 0 && v.x + v.y > 0.0) { v *= 1.0 - btm_picture_pixel(R_lit, vec2<i32>(p.at))[own - 1]; }
    return vec4<f32>(p.b.rgb * v.x, top_of(p.b.rgb) * v.y);
}
