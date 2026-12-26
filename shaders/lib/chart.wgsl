// The one shape covers a part of a picture of a fixed size, whose places are its pixels. The script says which step of the work it is.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let part = chart_part(i32(btm_data(0).x));
    return BtmCorner(part.xy + (side(corner) * 0.5 + 0.5) * part.zw, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}
