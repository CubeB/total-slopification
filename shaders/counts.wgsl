fn paint(p: BtmPoint) -> vec4<f32> {
    let step = i32(btm_data(0).x);
    let c = vec2<i32>(p.at - level_place(level_of(step)));
    if (step == 0) { return vec4<f32>(counts(shore_of(vec2<f32>(c))), 0.0, 1.0); }
    let size = vec2<i32>(level_size(step - 1));
    var sum = vec2<f32>(0.0);
    for (var i = 0; i < 4; i++) {
        let q = c * 2 + vec2<i32>(i & 1, i >> 1u);
        if (all(q < size)) { sum += btm_picture_pixel(R_counts, vec2<i32>(level_place(step - 1)) + q).rg; }
    }
    return vec4<f32>(min(sum, vec2<f32>(1.0)), 0.0, 1.0);
}
