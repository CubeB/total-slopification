// Where a shadow may be, in blocks of 16 pixels: for each thing of the field a rectangle from it, away from the sun, to where its shadow
// ends, and how high it is: a tree that leans both stands and flies (cast.wgsl). The third value of what is sent beside a thing is how high it is over the ground there.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let a = btm_data(shape * 2);
    let b = btm_data(shape * 2 + 1);
    let top = a.z + a.w;
    let fall = clamp(b.w, 0.0, 400.0) + 24.0;
    let from_ = vec2<f32>(a.x, a.y - top * 0.5);
    let to = vec2<f32>(a.x - SUN.x * fall, a.y - SUN.z * fall - (top - fall) * 0.5);
    let along = normalize(to - from_ + vec2<f32>(0.001, 0.0));
    let across = vec2<f32>(-along.y, along.x);
    let wide = b.x + a.w * 0.25 + 28.0;
    let c = side(corner);
    let end = select(from_ - along * wide, to + along * wide, c.x > 0.0);
    return BtmCorner(end + across * c.y * wide, vec4<f32>(1.0, select(as_top(top + 4.0), 0.0, b.y == 1.0), select(0.0, as_top(top + 4.0), b.y != 0.0 || a.z - 4.0 < btm_view.sea), 0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return p.a; }
