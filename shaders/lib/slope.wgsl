// The slope of the water's surface at a place, `wet` of it.
fn slope_at(at: vec2<f32>, wet: f32) -> vec2<f32> {
    if (wet <= 0.0) { return vec2<f32>(0.0); }
    return 0.5 * vec2<f32>(
        water_at(at + vec2<f32>(1.0, 0.0)).x - water_at(at - vec2<f32>(1.0, 0.0)).x,
        water_at(at + vec2<f32>(0.0, 1.0)).x - water_at(at - vec2<f32>(0.0, 1.0)).x) * wet;
}

// The tile of the web at a place in it, each cell of the 24 by 24 being 1.
fn web_at(p: vec2<f32>) -> vec4<f32> {
    let wide = web_wide();
    if (wide >= 768.0) { return btm_picture(R_web, p * 32.0); }
    let q = p * wide / 24.0;
    return btm_picture(R_web, q - floor(q / wide) * wide + 1.0);
}
