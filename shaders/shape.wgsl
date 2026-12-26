// The shape of what each pixel shows (lib/shape.wgsl): a model's as btm has it, and the ground's (floor.wgsl).
fn step_at(at: vec2<f32>) -> vec4<f32> {
    if (is_model(at)) {
        let n = btm_normal(at);
        return vec4<f32>(n.x, n.z, btm_height(at), MODEL);
    }
    let f = btm_picture(R_floor, at);
    if (f.z < btm_view.sea) { return vec4<f32>(0.0, 0.0, btm_view.sea, WATER); }
    return vec4<f32>(f.xyz, GROUND);
}
