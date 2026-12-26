// The gusts' push, added up. A gust is two values: its middle, radius and width; its strength.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let g = btm_data(shape * 2);
    let c = side(corner) * (g.z + g.w);
    return BtmCorner(g.xy + c, vec4<f32>(c, g.zw), btm_data(shape * 2 + 1), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let r = length(p.a.xy);
    let x = (r - p.a.z) / max(p.a.w, 1.0);
    if (abs(x) >= 1.0 || r < 0.01) { return vec4<f32>(0.0); }
    // steep in front, and long behind
    let band = select((1.0 - x * x) * (1.0 - x * x), 1.0 - smoothstep(0.0, 0.7, x), x > 0.0);
    return vec4<f32>(p.a.xy / r * band * p.b.x, 0.0, 0.0);
}
