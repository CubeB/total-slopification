// What a hot one adds to the glow.
fn paint(p: BtmPoint) -> vec4<f32> {
    if (p.b.w <= 0.02) { return vec4<f32>(0.0); }
    let seen = flying_seen(px(p.at / part()), p.a.w);
    return vec4<f32>(select(dimmed(glowing(p.b.w) * 1.5, seen), vec3<f32>(0.0), seen == 0u), 0.0);
}
