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
