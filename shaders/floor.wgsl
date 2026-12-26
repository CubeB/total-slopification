// The ground's shape, a pixel for one of the world's: its normal's x and z, its height and GROUND; under the sea the bed's height, 0, the sea's
// and WATER. It is drawn when the view has moved.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    var h = relief(at).x;
    for (var i = 0; i < 6; i++) { h = mix(h, relief(vec2<f32>(at.x, at.y + h * 0.5)).x, 0.8); }
    if (h < btm_view.sea) { return vec4<f32>(h, 0.0, btm_view.sea, WATER); }
    let q = vec2<f32>(at.x, at.y + h * 0.5);
    let d = 11.0;
    let slope = vec2<f32>(relief(q + vec2<f32>(d, 0.0)).y - relief(q - vec2<f32>(d, 0.0)).y, relief(q + vec2<f32>(0.0, d)).y - relief(q - vec2<f32>(0.0, d)).y) / (2.0 * d);
    return vec4<f32>(-slope / sqrt(1.0 + dot(slope, slope)), h, GROUND);
}
