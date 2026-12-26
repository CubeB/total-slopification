fn paint(p: BtmPoint) -> vec4<f32> {
    let seen = flying_seen(px(p.at / part()), p.a.w);
    if (seen == 0u) { return vec4<f32>(0.0); }
    let sun = normalize(SUN);
    let n = p.a.xyz;
    let shine = pow(max(dot(n, normalize(sun + EYE)), 0.0), 24.0);
    var c = p.b.rgb * (0.40 + 0.75 * max(dot(n, sun), 0.0)) + 0.35 * shine;
    c = c * (1.0 - 0.5 * p.b.w) + glowing(p.b.w) * 1.3;
    if (seen == 1u) { c = vec3<f32>(luma(c) * 0.45); }
    return vec4<f32>(c, 1.0);
}
