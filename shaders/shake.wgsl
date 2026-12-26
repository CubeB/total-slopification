// The view moved as a whole. The value 1 is the turn back, made smaller: its cosine and sine; and the middle of the picture as it is shown.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let v = btm_data(0);
    let d = at - v.zw;
    let from_ = btm_view.size * 0.5 + vec2<f32>(v.x * d.x + v.y * d.y, v.x * d.y - v.y * d.x);
    return vec4<f32>(btm_world(mid(clamp(px(from_), vec2<i32>(0), px(btm_view.size) - 1))), 1.0);
}
