const R_tags: i32 = 0;
const R_shape: i32 = 1;
const R_noise: i32 = 2;
const R_stains: i32 = 3;
const R_push: i32 = 4;
const R_breeze: i32 = 5;
const R_marks: i32 = 6;
const R_floor: i32 = 7;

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

// The shape of what each pixel shows: the x and z of its normal, its height, and what it is. Places are in map axes from the view's
// corner: x to the right, y up, z down the map; the point (x, y, z) shows in row z - y / 2.
const GROUND = 0.0;
const MODEL = 1.0;
const WATER = 2.0;

fn shape_px(p: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shape, p); }

fn noise(p: vec2<f32>) -> vec4<f32> { return btm_picture(R_noise, p * 256.0); }

// How green a colour is: grass, over which the wind goes.
fn green(c: vec3<f32>) -> f32 {
    let g = max(c.g, 0.004);
    return smoothstep(-0.02, 0.07, (g - c.r) / g) * smoothstep(0.08, 0.24, (g - c.b) / g) * smoothstep(0.03, 0.09, g);
}

// The ground with stains and marks, and the wind over its grass: what these add to the scene, or take. Only the light on a pixel changes: none is
// moved or blended with another. It is worked out for the terrain's own colour, also in the few pixels of wet ground, which the water has changed.

// From -0.5 to 0.5, with nothing in common between neighbours.
fn speck_at(m: vec2<i32>) -> f32 {
    var h = (u32(m.x) * 0x9e3779b1u) ^ (u32(m.y) * 0x85ebca6bu);
    h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
    h = (h ^ (h >> 12u)) * 0x297a2d39u;
    return f32((h ^ (h >> 15u)) & 0xffffu) / 65535.0 - 0.5;
}

// How much the wind's waves and a gust's push change what is wholly green, at the most: half a step of a colour is not seen.
const LEAST = 0.5 / 255.0;
fn flat_grass(hard: f32) -> f32 { return (1.0 - exp(-hard * 1.1)) * 0.40; }
fn most_of(waves: f32, hard: f32) -> f32 { return (waves + flat_grass(hard) * 1.45) * 1.8; }

// Shapes are the blocks of the view, and one with no grass, no stain and no mark in it isn't drawn. The smaller levels of these pictures tell: they
// have the mean of what is there. The corners of a block are read too, as a level's pixels aren't quite the blocks'. The marks have no such levels:
// none is less than 4 pixels wide, so places 2.7 apart find all.
const BLOCK = 32.0;
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let columns = i32(ceil(btm_view.size.x / BLOCK));
    let first = vec2<f32>(f32(shape % columns), f32(shape / columns)) * BLOCK;
    var grass = 0.0;
    var hard = 0.0;
    var has_stain = 0.0;
    var has_mark = 0.0;
    for (var i = 0; i < 9; i++) {
        let q = first + vec2<f32>(f32(i % 3), f32(i / 3)) * BLOCK * 0.5;
        if (also().y != 0.0) { grass = max(grass, btm_picture_level(R_floor, q, 4.0).w); }
        if (how_windy().w != 0.0) { hard = max(hard, length(btm_picture(R_push, q).xy)); }
        if (also().x != 0.0) { has_stain += dot(btm_picture_level(R_stains, q, 4.0), vec4<f32>(1.0)); }
    }
    if (has().z != 0.0) {
        for (var i = 0; i < 169 && has_mark == 0.0; i++) {
            let q = first + vec2<f32>(f32(i % 13), f32(i / 13)) * BLOCK / 12.0;
            has_mark = btm_picture(R_marks, q * finest()).a;
        }
    }
    // the waves' light is no more than this (breeze.wgsl)
    let blown = grass * most_of(min(how_windy().y, 2.0) * 0.15, hard);
    if (blown < LEAST && has_stain + has_mark <= 0.0) { return BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0)); }
    let to = min(first + (side(corner) * 0.5 + 0.5) * BLOCK, btm_view.size);
    return BtmCorner(to * on_view(), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / on_view()); }

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let p = px(at);
    if (!ground_at(p)) { return vec4<f32>(0.0); }
    let base = btm_world(mid(p));
    var c = base;
    let grass = select(0.0, green(c), also().y != 0.0);
    var stain = vec4<f32>(0.0);
    if (also().x != 0.0) { stain = 1.0 - exp(-btm_picture(R_stains, at)); }
    var mark = vec2<f32>(0.0);
    if (has().z != 0.0) { mark = btm_picture_pixel(R_marks, vec2<i32>(mid(p) * finest())).rg; }
    var hard = 0.0;
    var waves = 0.0;
    if (grass > 0.0) {
        if (how_windy().w != 0.0) { hard = length(btm_picture(R_push, at).xy); }
        if (how_windy().y > 0.0) { waves = btm_picture(R_breeze, at).x; }
    }
    let blown = grass * most_of(abs(waves), hard) >= LEAST;
    if (!blown && stain.r + stain.g + stain.b + mark.r + mark.g < 0.004 || !is_ground(p) || shape_px(p).w != GROUND) { return vec4<f32>(0.0); }
    let gray = (mask_at(p) & 3u) == 1u;
    let part = select(1.0, 0.4, gray);
    let m = map_at(at);
    let grain = noise(floor(m) / 61.0);
    // another number for each pixel of the map, so that an edge is as crisp as the ground is
    let speck = speck_at(vec2<i32>(floor(m)));
    if (blown) {
        // grass laid flat shows its bright side, in streaks
        let light = waves + flat_grass(hard) * (0.25 + 1.2 * smoothstep(0.32, 0.68, grain.w));
        c *= 1.0 + light * (0.55 + 0.9 * grain.y + 0.7 * speck) * grass * part * (1.0 - stain.r);
    }
    if (stain.r + stain.g > 0.004) {
        // the soft stain is made ragged pixel by pixel, where it is neither whole nor none
        let soot = smoothstep(0.10, 0.80, stain.r + (grain.x + grain.w - 1.0 + speck * 0.9) * 2.2 * stain.r * (1.0 - stain.r)) * part;
        let singed = clamp(stain.g * (0.65 + 0.7 * grain.z + speck * 0.6), 0.0, 1.0) * part;
        c = mix(c, vec3<f32>(luma(c)) * vec3<f32>(0.92, 0.76, 0.56), singed * select(0.62, 0.0, gray));
        c = mix(c, c * vec3<f32>(0.17, 0.16, 0.16) + 0.004, soot * 0.95);
    }
    if (stain.b > 0.004) {
        let oil = smoothstep(0.15, 0.75, stain.b + speck * 1.4 * stain.b * (1.0 - stain.b)) * part;
        c = mix(c, c * vec3<f32>(0.24, 0.22, 0.23) + 0.004, oil * 0.92);
        if (!gray) {
            // the sky on it, and the colours of a thin film where it thins out
            let slick = noise(m / 190.0);
            let film = 0.5 + 0.5 * cos(TAU * (slick.x * 3.0 + stain.a * 1.3 + vec3<f32>(0.0, 0.33, 0.67)));
            let shine = smoothstep(0.50, 0.78, slick.z);
            c += oil * (film * vec3<f32>(0.11, 0.095, 0.13) * (0.10 + stain.a * 0.8) * smoothstep(0.36, 0.66, slick.y) + vec3<f32>(0.075, 0.09, 0.11) * shine);
        }
    }
    c *= (1.0 - 0.80 * mark.r * select(1.0, 0.5, gray)) * (1.0 + 0.90 * mark.g * select(1.0, 0.5, gray));
    return vec4<f32>(max(c, vec3<f32>(0.0)) - base, 0.0);
}
