fn step_at(at: vec2<f32>) -> vec4<f32> {
    let px = btm_view.size / btm_picture_size(R_from);
    var c = btm_picture(R_from, at).rgb * 0.25;
    for (var i = 0; i < 4; i++) {
        let o = vec2<f32>(f32(i & 1), f32(i >> 1u)) * 2.0 - 1.0;
        c += btm_picture(R_from, at + o * px).rgb * 0.125;
        let side = select(vec2<f32>(0.0, 2.0), vec2<f32>(2.0, 0.0), i < 2) * o.x;
        c += btm_picture(R_from, at + side * px).rgb * 0.0625;
    }
    return vec4<f32>(c, 1.0);
}
