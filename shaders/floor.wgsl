// The ground's shape, under the sea too, at half the world's size: its normal's x and z, and its height; and how green the
// map is there, of its four pixels the most (land.wgsl). It is drawn when the view has moved.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    var h = relief(at).x;
    for (var i = 0; i < 6; i++) { h = mix(h, relief(vec2<f32>(at.x, at.y + h * 0.5)).x, 0.8); }
    let q = vec2<f32>(at.x, at.y + h * 0.5);
    let d = 11.0;
    let slope = vec2<f32>(relief(q + vec2<f32>(d, 0.0)).y - relief(q - vec2<f32>(d, 0.0)).y, relief(q + vec2<f32>(0.0, d)).y - relief(q - vec2<f32>(0.0, d)).y) / (2.0 * d);
    var grass = 0.0;
    for (var i = 0; i < 4; i++) { grass = max(grass, green(btm_map_colour(map_at(at) + vec2<f32>(f32(i & 1), f32(i >> 1u)) - 0.5))); }
    return vec4<f32>(-slope / sqrt(1.0 + dot(slope, slope)), h, grass);
}
