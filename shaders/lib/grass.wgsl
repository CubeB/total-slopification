// How green a colour is: grass, over which the wind goes.
fn green(c: vec3<f32>) -> f32 {
    let g = max(c.g, 0.004);
    return smoothstep(-0.02, 0.07, (g - c.r) / g) * smoothstep(0.08, 0.24, (g - c.b) / g) * smoothstep(0.03, 0.09, g);
}
