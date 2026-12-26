// What a pixel shows and how it faces, in a byte: what it is (lib/kinds.wgsl), and from 4 on the way of its normal, in eight steps each for x
// and z. A picture that is finer than the light and the shade on it finds the one of them that is like its own pixel by it (last.wgsl).
fn like(what: f32, n: vec2<f32>) -> f32 {
    let k = clamp(round((n * 0.5 + 0.5) * 7.0), vec2<f32>(0.0), vec2<f32>(7.0));
    return what + 4.0 * (k.x + 8.0 * k.y);
}
