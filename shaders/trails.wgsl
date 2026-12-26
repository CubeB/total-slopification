fn paint(p: BtmPoint) -> vec4<f32> {
    let t = btm_view.time;
    let m = map_at(p.at) + vec2<f32>(0.0, p.a.z * 0.5);
    let n = noise(m / 118.0 + vec2<f32>(t * 0.006, -t * 0.004));
    let fine = noise(m / 41.0 + n.zw * 0.10);
    let wide = smoothstep(2.0, 9.0, p.a.y);
    let alpha = trail_at(p, fine, n, wide);
    if (alpha < 0.002) { return vec4<f32>(0.0); }
    let sun = 0.86 + 0.24 * p.b.w + 0.35 * (fine.z - 0.5) * wide;
    let c = p.b.rgb * sun + p.c.rgb * (p.b.rgb * 0.8 + 0.12);
    return vec4<f32>(c / (1.0 + 0.25 * max(top_of(c) - 0.6, 0.0)), alpha);
}
