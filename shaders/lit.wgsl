// How much of each of the lights that cast shadows is hidden, a number for each.
fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    let s = shape_px(px(at));
    let q = point_of(at, s.z);
    let to = p.a.xyz - q;
    let v = lit_by(s, to, p.a.w);
    var out = vec4<f32>(0.0);
    if (v.x + v.y > 0.004) {
        let across = max(length(to.xz), 0.5);
        // up to a little short of the light, which the thing that gives it may stand around
        let n = normal_of(s);
        out[i32(p.b.w + 0.5) - 1] = hidden(q + n * 1.5, to / across, across - 7.0, 0.036 * shadow_soft(), 22, 0.0, tops()) * shadow_strong();
    }
    return out;
}
