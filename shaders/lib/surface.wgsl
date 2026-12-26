fn water_at(at: vec2<f32>) -> vec2<f32> {
    let w = btm_picture(R_surface, held_in(at));
    return vec2<f32>(w.r, max(w.g, w.a));
}
