// Each shape is one light, over all that it reaches.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let at = btm_data(shape * 2);
    let up = 5.0 + at.w * 0.10;
    // a ball's picture is a little higher than wide, as a row is half a step up
    let off = side(corner) * vec2<f32>(1.0, 1.12) * at.w - vec2<f32>(0.0, up * 0.5);
    return BtmCorner((at.xy + off) * part(), lamp(shape), btm_data(shape * 2 + 1), vec4<f32>(0.0));
}
