// How far a place is out on the deep sea, 0 in the shallows and 1 over the deep.
fn far_out(s: vec2<f32>) -> f32 {
    return smoothstep(0.22, 0.85, clamp(s.x / 230.0, 0.0, 1.0) * 0.72 + clamp(s.y / 75.0, 0.0, 1.0) * 0.28);
}

// The distance and depth, the depth away from the shore taken from a little to the side, so that no edge of the heights' grid shows.
fn soft_shore(m: vec2<f32>, s: vec2<f32>) -> vec2<f32> {
    if (s.x < 12.0) { return s; }
    let to = (noise(m / 420.0).zw - 0.5) * 170.0 + (noise(m / 120.0).xy - 0.5) * 60.0;
    let there = shore(m + to * smoothstep(12.0, 70.0, s.x));
    return vec2<f32>(s.x, mix(s.y, max(there.y, 0.0), smoothstep(12.0, 50.0, s.x)));
}
const RUN_UP = 7.0;
