fn paint(p: BtmPoint) -> vec4<f32> {
    let long = p.a.z * 2.0;
    let o = case_outline(p);
    let v = o.y;
    if (abs(v) > 1.0) { return vec4<f32>(0.0); }
    let seen = flying_seen(px(p.at / part()), p.c.z);
    if (seen == 0u) { return vec4<f32>(0.0); }
    // round, of polished metal: a bright line along it, on the side of the light
    let n = vec3<f32>(vec2<f32>(-p.c.y, p.c.x) * v, sqrt(1.0 - v * v));
    let light = normalize(vec3<f32>(-0.55, -0.60, 0.75));
    let shine = pow(max(dot(n, normalize(light + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 14.0);
    var c = p.b.rgb * (0.18 + 0.85 * max(dot(n, light), 0.0)) + vec3<f32>(1.0, 0.93, 0.72) * 0.7 * shine;
    if (o.z != 0.0) { c *= 0.5; }
    // the open mouth
    if (long - o.x < max(0.10 * long, 1.0) * sqrt(1.0 - 0.8 * v * v)) { c = p.b.rgb * 0.10; }
    if (seen == 1u) { c = vec3<f32>(luma(c) * 0.45); }
    return vec4<f32>(c, p.b.w);
}
