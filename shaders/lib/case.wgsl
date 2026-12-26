// Cartridge cases: flat pictures that face the eye, each seen from its side, over the picture and the wreckage. Columns: x, y, height,
// length, angle, red, green, blue, thickness as a part of the length, alpha. A corner has its place on the case, along it to its mouth and
// across it, half the length and half the thickness; the colour and alpha; the way it points, and the height.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(thing_of(shape));
    let long = max(col(r, 3), 0.0);
    let angle = col(r, 4);
    let along = vec2<f32>(cos(angle), sin(angle));
    // a small one is still seen
    let size = vec2<f32>(long * 0.5, max(long * clamp(col(r, 8), 0.0, 1.0) * 0.5, 0.75));
    let p = side(corner) * size;
    let at = vec2<f32>(col(r, 0), col(r, 1)) - frame() + along * p.x + vec2<f32>(-along.y, along.x) * p.y;
    return BtmCorner(at * part(), vec4<f32>(p, size), vec4<f32>(col(r, 5), col(r, 6), col(r, 7), clamp(col(r, 9), 0.0, 1.0)), vec4<f32>(along, col(r, 2), 0.0));
}

// Along it from its base, how far across it (its edges are at -1 and 1), and whether it is in the groove.
fn case_outline(p: BtmPoint) -> vec3<f32> {
    let size = p.a.zw;
    let long = size.x * 2.0;
    let x = p.a.x + size.x;
    let slim = 1.0 - smoothstep(0.30, 0.42, size.y / size.x);
    // the rim, the groove above it, the body and the neck, which a thick one hardly has: that is a gun's
    let rim = max(0.08 * long, 1.0);
    let groove = x >= rim && x < rim + 0.06 * long;
    var half = mix(0.90, 0.82, x / long) - mix(0.04, 0.26, slim) * smoothstep(0.66, 0.78, x / long);
    half = select(select(half, 0.80, groove), 1.0, x < rim);
    return vec3<f32>(x, p.a.y / max(half * size.y, 0.75), select(0.0, 1.0, groove));
}
