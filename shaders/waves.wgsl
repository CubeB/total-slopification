// What the water does at a place of the map, whatever the picture shows there: its slope and height, and how much foam covers it.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let m = map_at(at);
    let s = shore(m);
    if (s.x < -RUN_UP - 8.0) { return vec4<f32>(0.0); }
    let here = water_at(at);
    let t = btm_view.time;
    var foam = 0.0;
    if (here.y > 0.003) {
        // foam: whole where there is much, a lace of bubbles where there is little
        let bub = web_at((m / 222.0 + vec2<f32>(t * 0.004, 0.0)) * 24.0);
        let lace = 1.0 - smoothstep(0.0, 0.5, min(bub.r, bub.g * 1.3));
        let level = lace * 0.55 + noise(m / 23.0).w * 0.45;
        let cover = smoothstep(1.02 - here.y * 1.15, 1.32 - here.y * 1.0, level + 0.28);
        foam = clamp(cover, 0.0, 1.0) * min(0.35 + here.y, 0.92);
    }
    return vec4<f32>(slope_at(at, smoothstep(-1.0, 1.5, s.x)), here.x, foam);
}
