// The most of the hot air's strength, and its height. Columns: x, y, height, radius, strength.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let c = side(corner);
    let radius = max(col(r, 3), 1.0);
    return BtmCorner(vec2<f32>(col(r, 0), col(r, 1)) - frame() + c * radius, vec4<f32>(c, col(r, 4), col(r, 2)), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let r = length(p.a.xy);
    if (r >= 1.0) { return vec4<f32>(0.0); }
    let v = (1.0 - r * r) * (1.0 - r * r);
    return vec4<f32>(v * p.a.z, p.a.w + 1024.0, 0.0, 0.0);
}
