// The offsets of hot air, in pixels: columns of air that rise, the larger ones slower. They are the map's, so that they stay where
// they are as the view goes along.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let f = btm_picture(R_heat, at);
    if (f.x < 0.03) { return vec4<f32>(0.0); }
    let s = shape_px(px(at));
    // what is far over the hot air is nearer to the eye than it
    let part = f.x * (1.0 - select(0.0, smoothstep(16.0, 48.0, s.z - (f.y - 1024.0)), s.w == MODEL));
    let m = map_at(at);
    let t = btm_view.time;
    let slow = noise(vec2<f32>(m.x / 150.0, (m.y + t * 34.0) / 230.0));
    let sway = (slow.zw - 0.5) * 0.10;
    let quick = noise(vec2<f32>(m.x / 78.0, (m.y + t * 61.0) / 130.0) + sway);
    let off = (slow.xy - 0.5) * 3.4 + (quick.yz - 0.5) * 3.0;
    return vec4<f32>(off / (1.0 + length(off)) * vec2<f32>(1.0, 0.85) * part, 0.0, 0.0);
}
