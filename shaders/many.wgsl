fn part() -> f32 { return 1.0; }

// The bends by the square of their strength, the sum of the squares, and that of the strengths, in steps of 16 pixels.
fn paint(p: BtmPoint) -> vec4<f32> {
    let v = ring_at(p).xy / 16.0;
    let s = dot(v, v);
    return vec4<f32>(v * s, s, sqrt(s));
}
