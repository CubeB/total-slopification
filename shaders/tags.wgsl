// What each pixel is to the effects, in a byte (lib/tags.wgsl), and what it shows and how it faces, in another (lib/seen.wgsl). The beams' ends are after the numbers of the frame.
fn on_beam(at: vec2<f32>) -> bool {
    for (var i = 0; i < i32(also().w); i++) {
        let b = btm_data(BEAMS + i);
        let d = b.zw - b.xy;
        let t = clamp(dot(at - b.xy, d) / max(dot(d, d), 0.01), 0.0, 1.0);
        let off = at - b.xy - d * t;
        if (dot(off, off) < 4.0) { return true; }
    }
    return false;
}

fn effect(at: vec2<f32>) -> vec4<f32> {
    var tag = u32(btm_sight(at));
    if (tag == 0u) { return vec4<f32>(0.0, 0.0, 0.0, 1.0); }
    let kind = btm_kind(at);
    let over = btm_over(at);
    if (kind == BTM_GROUND && over == 0) { tag |= 4u; }
    let model = is_model(at);
    let ground = btm_picture_pixel(R_floor, vec2<i32>(at));
    var shows = like(ground.w, select(ground.xy, vec2<f32>(0.0), ground.w == WATER));
    if (model) {
        tag |= 32u;
        shows = like(MODEL, btm_normal(at).xz);
    }
    if (kind == BTM_SHOT) {
        tag |= 8u;
        if (on_beam(at)) { tag |= 16u; } else if (!model) { tag |= 64u; }
    }
    if (kind == BTM_BLAST) { tag |= 72u; }
    if (over == BTM_FLAME) { tag |= 72u; }
    if (over == BTM_SPARK) { tag |= 8u; }
    if (over == BTM_LIGHT) { tag |= 128u; }
    return vec4<f32>(f32(tag) / 255.0, shows / 255.0, 0.0, 1.0);
}
