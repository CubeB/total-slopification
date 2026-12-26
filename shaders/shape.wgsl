// The shape of what each pixel shows (lib/shape.wgsl): a model's as btm has it, and the ground's (floor.wgsl).
fn step_at(at: vec2<f32>) -> vec4<f32> {
    if (is_model(at)) {
        let n = btm_normal(at);
        return vec4<f32>(n.x, n.z, btm_height(at), MODEL);
    }
    let f = btm_picture_pixel(R_floor, vec2<i32>(at));
    return vec4<f32>(select(f.x, 0.0, f.w == WATER), f.yzw);
}
