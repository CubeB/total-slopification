// The shape of the pictures of trees that fall or lie: a round body along the line from the foot to the top, which casts a shadow and takes
// light like a model. Each is three values: its foot in the view, the ground's height there and half its picture's width; the way from its foot
// to its top on the screen, how much longer it is than its picture, and the picture's rows over the foot; the sine and cosine of its lean.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let a = btm_data(shape * 3);
    let b = btm_data(shape * 3 + 1);
    let c = side(corner);
    let along = select(-6.0, b.w * b.z + 4.0, c.x > 0.0);
    return BtmCorner((a.xy + b.xy * along + vec2<f32>(-b.y, b.x) * c.y * a.w) * part(), a, b, btm_data(shape * 3 + 2));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    if (btm_kind(at) != BTM_FEATURE || is_model(at)) { return vec4<f32>(0.0); }
    let to = p.b.xy;
    let half = p.a.w;
    let d = at - p.a.xy;
    let row = max(dot(d, to) / p.b.z, 0.0);
    let turned = clamp((d.y * to.x - d.x * to.y) / half, -0.95, 0.95);
    let round_ = sqrt(1.0 - turned * turned);
    // upright it faces south as much as up
    let n = normalize(vec3<f32>(-to.y * turned, round_ * (0.5 + 0.5 * p.c.x), to.x * turned + round_ * 0.5 * p.c.y));
    // the view shows heights at half their size
    return vec4<f32>(n.x, n.z, p.a.z + half * 0.6 * round_ * p.c.x + 2.0 * p.c.y * row, MODEL);
}
