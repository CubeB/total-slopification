// What each light gives a place, by the pixel of the view there, and how brightly it is thrown back.
fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    let s = shape_px(px(at));
    var v = lit_by(s, p.a.xyz - point_of(at, s.z), p.a.w);
    let own = i32(p.b.w + 0.5);
    if (own > 0 && v.x + v.y > 0.0) { v *= 1.0 - btm_picture_pixel(R_lit, vec2<i32>(p.at))[own - 1]; }
    return vec4<f32>(p.b.rgb * v.x, top_of(p.b.rgb) * v.y);
}
