// The craters in the shape of the ground, for the lights: what is added to the normal. Columns: x, y, radius, alpha.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let c = side(corner) * col(r, 2) * CRATER;
    return BtmCorner((vec2<f32>(col(r, 0), col(r, 1)) - frame() + c) * part(), vec4<f32>(c, max(col(r, 2), 1.0), clamp(col(r, 3), 0.0, 1.0)), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    if (!is_ground(px(p.at / part()))) { return vec4<f32>(0.0); }
    let slope = dish_slope(p.a.xy, map_at(p.at / part()), p.a.z);
    return vec4<f32>(-slope / sqrt(1.0 + dot(slope, slope)) * p.a.w, 0.0, 0.0);
}
