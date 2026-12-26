// The light that the wind's waves put on grass, at half the world's size, as it has nothing finer.
// Light and shade that run along a way: long fronts, with ripples on them.
fn run_at(m: vec2<f32>, way: vec2<f32>, t: f32) -> f32 {
    let q = vec2<f32>(dot(m, way), dot(m, vec2<f32>(-way.y, way.x)));
    let big = noise(vec2<f32>((q.x - t * 74.0) / 700.0, q.y / 1150.0));
    let ripple = noise(vec2<f32>((q.x - t * 98.0) / 235.0, q.y / 610.0) + big.zw * 0.06);
    let v = (big.x - 0.5) * 1.7 + (ripple.y - 0.5) * 1.5;
    return smoothstep(0.02, 0.42, v) - 0.75 * smoothstep(0.02, 0.5, -v);
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let how = how_windy();
    var push = vec2<f32>(0.0);
    if (how.w != 0.0) { push = btm_picture(R_push, at).xy; }
    push *= min(1.0, 2.0 / max(length(push), 0.001));
    // a gust pushes the waves before it
    let q = map_at(at) - push * 46.0;
    var light = run_at(q, winds().xy, how.z);
    if (how.x > 0.0) { light = mix(light, run_at(q, winds().zw, how.z), how.x); }
    return vec4<f32>(light * min(how.y, 2.0) * 0.15, 0.0, 0.0, 0.0);
}
