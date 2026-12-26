// The wreckage among what flies in the field of what casts shadows. None is too small for a texel of it.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let s = shard_of(shape);
    let c = shard_corner(corner, s.size, s.turn, 1.2);
    return BtmCorner((s.at + vec2<f32>(0.0, s.h * 0.5) + c.p.xz) / cast_texel(), vec4<f32>(s.h + c.p.y), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return vec4<f32>(0.0, 0.0, 1.0, p.a.x); }
