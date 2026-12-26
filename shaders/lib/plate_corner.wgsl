// The normal and the height in the first four numbers, the colour and heat in the next.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let s = shard_of(shape);
    let c = shard_corner(corner, s.size, s.turn, 0.6);
    let at = select(NOWHERE, (s.at + vec2<f32>(c.p.x, c.p.z - c.p.y * 0.5)) * part(), dot(c.n, EYE) > 0.0);
    return BtmCorner(at, vec4<f32>(c.n, s.h + c.p.y), s.rgb, vec4<f32>(0.0));
}
