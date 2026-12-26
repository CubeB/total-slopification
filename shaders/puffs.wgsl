// Smoke. Columns: x, y, height, radius, alpha, red, green, blue, seed. A corner has its place in the puff, in its radii, a height half way
// up it and the alpha; the colour; the light that falls on it, and the way that comes from.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let at = vec2<f32>(col(r, 0), col(r, 1)) - frame();
    let h = col(r, 2);
    let radius = col(r, 3);
    var sum = vec3<f32>(0.0);
    var way = vec2<f32>(0.0);
    for (var i = 0; i < lamps(); i++) {
        let l = lamp(i);
        // a light within the smoke lights it from all around
        let d = vec3<f32>(l.at - at, (l.h - h) * 0.5);
        let far = length(d);
        let wide = max(l.radius, 1.0);
        let k = pow(max(1.0 - max(far - radius * 0.5, 0.0) / wide, 0.0), 2.0);
        sum += l.rgb * k;
        way += d.xy * k * top_of(l.rgb) * l.radius / wide / max(far + radius * 0.5, 1.0);
    }
    let c = side(corner) * 1.15;
    way /= max(length(way), 1.0);
    return BtmCorner(at + c * radius, vec4<f32>(c, h + radius * 0.5, col(r, 4)), vec4<f32>(col(r, 5), col(r, 6), col(r, 7), way.x), vec4<f32>(sum, way.y));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let off = p.a.xy;
    let r = length(off);
    let seed = fract(sin(col(row_of(p.shape), 8) * vec3<f32>(12.9898, 78.233, 37.719)) * 43758.547);
    let a = seed.x * TAU;
    let turned = vec2<f32>(cos(a) * off.x - sin(a) * off.y, sin(a) * off.x + cos(a) * off.y);
    let n = noise(turned * 0.13 + seed.yz);
    let fine = noise(turned * 0.31 + seed.zx + n.xy * 0.08);
    let lumps = n.z * 0.62 + fine.w * 0.38;
    let body = smoothstep(0.0, 0.5, 1.0 - r + (lumps - 0.5) * 1.05);
    var alpha = body * (1.0 - smoothstep(0.85, 1.15, r)) * p.a.w;
    // behind what is nearer to the eye
    let s = shape_px(px(p.at));
    alpha *= 1.0 - smoothstep(4.0, 26.0, s.z - p.a.z) * select(0.0, 1.0, s.w == MODEL);
    if (alpha < 0.002) { return vec4<f32>(0.0); }
    // a ball, with lumps
    let normal = normalize(vec3<f32>(off + (fine.xy - 0.5) * 0.9 + (n.xy - 0.5) * 0.7, 0.75));
    let sun = 0.62 + 0.5 * dot(normal, normalize(vec3<f32>(-0.62, -0.55, 0.6))) * (0.6 + 0.4 * lumps);
    let from_light = 0.45 + 0.55 * dot(normal.xy, vec2<f32>(p.b.w, p.c.w));
    let c = p.b.rgb * sun + p.c.rgb * max(from_light, 0.0) * (p.b.rgb * 0.8 + 0.12);
    return vec4<f32>(c / (1.0 + 0.25 * top_of(c)), alpha);
}
