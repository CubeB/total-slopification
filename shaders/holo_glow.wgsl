// What it adds to the glow, whose picture is half as large as the view.
fn paint(p: BtmPoint) -> vec4<f32> {
    let k = fine();
    let first = vec2<i32>(floor(p.at * 0.5)) * 2 * k;
    let number = i32(p.b.w + 0.5);
    var sum = vec3<f32>(0.0);
    var most = vec3<f32>(0.0);
    for (var j = 0; j < 4; j++) {
        let q = first + k * vec2<i32>(j & 1, j >> 1u) + k / 2;
        let seen = mask_at(q) & 3u;
        if (seen == 0u || number_at(q) != number) { continue; }
        var light = p.b.rgb * holo_at(q, p.a, number).x * p.a.w;
        if (seen == 1u) { light = vec3<f32>(luma(light)) * 0.25; }
        sum += light * 0.25;
        most = max(most, light);
    }
    return vec4<f32>(mix(sum, most, 0.5) * 0.8, 0.0);
}
