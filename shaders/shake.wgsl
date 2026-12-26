// The view moved as a whole. The value 1 is the turn back, made smaller: its cosine and sine; and the middle of the picture as it is shown.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let v = btm_data(0);
    let d = at - v.zw;
    let from_ = btm_view.size * 0.5 + vec2<f32>(v.x * d.x + v.y * d.y, v.x * d.y - v.y * d.x);
    let size = btm_view.size * btm_view.scale;
    let from_px = clamp(floor(from_ * btm_view.scale), vec2<f32>(0.0), size - 1.0);
    return vec4<f32>(btm_world((from_px + 0.5) / btm_view.scale), 1.0);
}
