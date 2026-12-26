fn step_at(at: vec2<f32>) -> vec4<f32> {
    let px = btm_view.size / btm_picture_size(R_from);
    var c = from_at(at, px) * 0.25;
    for (var i = 0; i < 4; i++) {
        let o = vec2<f32>(f32(i & 1), f32(i >> 1u)) * 2.0 - 1.0;
        c += from_at(at + o * px, px) * 0.0625;
        c += from_at(at + select(vec2<f32>(0.0, o.x), vec2<f32>(o.x, 0.0), i < 2) * px, px) * 0.125;
    }
    return vec4<f32>(c, 1.0);
}
