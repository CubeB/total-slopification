// So that they are lit and shaded as the models are. The alpha of 1 is what a model's last number is, too.
fn paint(p: BtmPoint) -> vec4<f32> {
    return vec4<f32>(p.a.xz, p.a.w, select(1.0, 0.0, flying_seen(px(p.at / part()), p.a.w) == 0u));
}
