// How far a place of the map's picture is from the shore, above 0 in the water, and how deep the water is there.
fn shore(m: vec2<f32>) -> vec2<f32> {
    let size = btm_map_size();
    if (any(m < vec2<f32>(0.0)) || any(m >= size)) { return vec2<f32>(-999.0); }
    let step = shore_step();
    let s = btm_picture(R_shore, clamp(m / step, vec2<f32>(0.5), floor(size / step) - 0.5));
    // its last number is 1 when it is ready
    return select(s.rg, vec2<f32>(-999.0), s.b < 0.999);
}
