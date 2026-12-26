// With many rings in the picture the strongest at a place has it, and bends it by few pixels, so that what stands there can be told.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let p = vec2<i32>(at);
    let b = btm_picture_pixel(R_bend, p);
    let by = btm_picture_pixel(R_many, p);
    if (by.z <= 0.0) { return b; }
    let c = also().z * mix(0.85, 1.0, smoothstep(1.2, 2.5, by.w * by.w / max(by.z, 0.000001)));
    let mean = by.xy / by.z * 16.0;
    let held = mean / sqrt(1.0 + dot(mean, mean) / 7.0);
    return mix(b, vec4<f32>(held, min(b.z, 0.08), min(b.w, 0.08)), c);
}
