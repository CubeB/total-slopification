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
