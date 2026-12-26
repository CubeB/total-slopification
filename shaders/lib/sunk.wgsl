// What the bed's shadow leaves of the picture: bluer the deeper it is, as the red is lost first.
fn sunk(dark: f32, deep: f32, seen: u32) -> vec3<f32> {
    let hue = mix(vec3<f32>(0.36, 0.40, 0.50), vec3<f32>(0.34, 0.50, 0.66), clamp(deep / 60.0, 0.0, 1.0));
    let x = shadow().x;
    return mix(vec3<f32>(1.0), hue, dark * mix(x, 1.0, 0.5 * step(0.001, x)) * select(1.0, 0.4, seen == 1u));
}
