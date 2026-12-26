// The height of a crater at a place in its radii from its middle, in its depth: a bowl, a rim thrown up around it, and lumps. The noise
// is the map's, so no two are the same.
fn dish(p: vec2<f32>, m: vec2<f32>) -> f32 {
    let n = noise(m * 0.0043);
    let f = noise(m * 0.017);
    let r = length(p) * (1.0 + (n.x - 0.5) * 0.24 + (f.y - 0.5) * 0.12);
    let b = min(r / 0.84, 1.0);
    let ledge = 0.10 * smoothstep(0.42, 0.50, r) * (1.0 - smoothstep(0.60, 0.80, r));
    let rim = 0.46 * bump(r - 0.93, 0.12) * (0.7 + 0.6 * n.y);
    let lumps = (f.z - 0.5) * 0.15 * (1.0 - smoothstep(0.85, 1.6, r)) * smoothstep(0.15, 0.6, r);
    return -(1.0 - b * b) * (1.0 - 0.25 * b) + ledge + rim + lumps;
}

// Its slope to the right and down, as steep as it is drawn.
fn dish_slope(at: vec2<f32>, m: vec2<f32>, radius: f32) -> vec2<f32> {
    let d = max(0.025, 1.0 / radius);
    let p = at / radius;
    let x = dish(p + vec2<f32>(d, 0.0), m + vec2<f32>(d * radius, 0.0)) - dish(p - vec2<f32>(d, 0.0), m - vec2<f32>(d * radius, 0.0));
    let y = dish(p + vec2<f32>(0.0, d), m + vec2<f32>(0.0, d * radius)) - dish(p - vec2<f32>(0.0, d), m - vec2<f32>(0.0, d * radius));
    return vec2<f32>(x, y) / (2.0 * d) * 0.58;
}

// A crater's quad, in its radii.
const CRATER = 2.3;
