// The lines, the edges and the bright front of what is being built. The glass itself is a look of the unit (lua/05_looks.lua).
fn paint(p: BtmPoint) -> vec4<f32> {
    let q = px(p.at);
    let number = i32(p.b.w + 0.5);
    let seen = mask_at(q) & 3u;
    if (number_at(q) != number || seen == 0u) { return vec4<f32>(0.0); }
    let h = holo_at(q, p.a, number);
    var add = p.b.rgb * h.x + 0.55 * h.y;
    if (seen == 1u) { add = vec3<f32>(luma(add)) * 0.25; }
    let c = btm_picture_pixel(R_scene, q).rgb;
    return vec4<f32>(add * max(1.0 - 0.35 * c, vec3<f32>(0.0)) * clamp(p.a.w, 0.0, 1.0), 0.0);
}
