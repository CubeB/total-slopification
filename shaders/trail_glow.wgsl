// What a colour brighter than the screen can show adds to the glow.
fn paint(p: BtmPoint) -> vec4<f32> {
    let over = top_of(p.b.rgb) - 1.0;
    let seen = btm_sight(p.at);
    if (over <= 0.0 || seen == 0) { return vec4<f32>(0.0); }
    let c = p.b.rgb / (over + 1.0) * min(over, 3.0) * trail_at(p, vec4<f32>(0.5), vec4<f32>(0.5), 0.0);
    return vec4<f32>(select(c, vec3<f32>(luma(c)) * 0.25, seen == 1), 0.0);
}
