// A shockwave's part at a place: how the picture is bent, and the light and the dark on it. A ring is two values: its middle, radius
// and width; its strength.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let g = btm_data(shape * 2);
    let c = side(corner) * (g.z + g.w);
    return BtmCorner((g.xy + c) * part(), vec4<f32>(c, g.zw), btm_data(shape * 2 + 1), vec4<f32>(0.0));
}

fn ring_at(p: BtmPoint) -> vec4<f32> {
    let r = length(p.a.xy);
    let x = (r - p.a.z) / max(p.a.w, 1.0);
    if (abs(x) >= 1.0 || r < 0.001) { return vec4<f32>(0.0); }
    let w = (1.0 - x * x) * (1.0 - x * x);
    let strong = clamp(p.b.x / 6.0, 0.0, 1.5);
    let lead = bump(x - 0.42, 0.16) * 0.20 * strong;
    let trail = bump(x + 0.35, 0.30) * 0.07 * strong;
    return vec4<f32>(-p.a.xy / r * p.b.x * w, lead, trail);
}
