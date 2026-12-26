// Where the shadows of wreckage may be, in blocks: from each piece, away from the sun, to the ground.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let s = shard_of(shape);
    let foot = vec2<f32>(s.at.x, s.at.y + s.h * 0.5);
    let ground = max(btm_map_height(foot + btm_view.camera), btm_view.sea);
    let fall = clamp(s.h - ground, 0.0, 600.0) + 12.0;
    let to = vec2<f32>(foot.x - SUN.x * fall, foot.y - SUN.z * fall - (s.h - fall) * 0.5);
    let along = normalize(to - s.at + vec2<f32>(0.001, 0.0));
    let across = vec2<f32>(-along.y, along.x);
    let wide = s.size + 24.0 + select(0.0, 24.0, ground <= btm_view.sea);
    let c = side(corner);
    let end = select(s.at - along * wide, to + along * wide, c.x > 0.0);
    return BtmCorner(end + across * c.y * wide, vec4<f32>(1.0, 0.0, as_top(s.h + s.size * 1.5), 0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return p.a; }
