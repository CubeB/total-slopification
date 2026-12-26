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
