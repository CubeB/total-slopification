// What gives light, at half the size.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let side = 2 * fine();
    let p = px(at - 0.99);
    var sum = vec3<f32>(0.0);
    var most = vec3<f32>(0.0);
    if (!any_gives(p, side)) { return vec4<f32>(0.0, 0.0, 0.0, 1.0); }
    for (var i = 0; i < side * side; i++) {
        let q = p + vec2<i32>(i % side, i / side);
        let m = mask_at(q);
        if ((m & 8u) == 0u || (m & 3u) == 0u) { continue; }
        let c = btm_world(mid(q));
        let top = top_of(c);
        // the colour keeps its hue as it is made brighter than the screen can show; a beam's is made purer, and brighter still, as
        // its line is a pixel or two wide and all of its light is in the halo
        let hue = c / max(top, 0.01);
        var light = mix(hue * hue, vec3<f32>(1.0), 0.06) * smoothstep(0.18, 0.95, top) * 1.6;
        if ((m & 16u) != 0u) { light = hue * hue * hue * smoothstep(0.05, 0.6, top) * 5.0; }
        light = dimmed(light, m & 3u);
        sum += light / f32(side * side);
        most = max(most, light);
    }
    // half of the brightest pixel's, so that a thin thing keeps its light as the picture is made smaller
    return vec4<f32>(mix(sum, most, 0.5), 1.0);
}
