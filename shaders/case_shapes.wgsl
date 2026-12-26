// Its shape, so that the ground's marks and shadows and the water's colour are not laid over it. A shape can't be half there: as a
// case fades, more and more of its pixels (always the same ones, whatever its turn) are again what is under it.
fn paint(p: BtmPoint) -> vec4<f32> {
    let cell = floor(p.a.xy * detail());
    let first = fract(sin(dot(cell, vec2<f32>(12.9898, 78.233))) * 43758.547);
    let there = abs(case_outline(p).y) <= 1.0 && p.b.w > first && flying_seen(px(p.at / part()), p.c.z) != 0u;
    return vec4<f32>(EYE.xz, p.c.z, select(0.0, 1.0, there));
}
