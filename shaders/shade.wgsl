// The part of the sun that reaches a place, by the pixel of the view there, and what that shows and how it faces, by which a finer picture
// finds the one of these that is like its own pixel (last.wgsl).
fn sun_at(at: vec2<f32>, s: vec4<f32>) -> f32 {
    // the water's shadows are on the bed
    if (s.w == WATER || shadow().z == 0.0) { return 1.0; }
    let n = normal_of(s);
    let q = point_of(at, s.z);
    var sun = 1.0;
    if (has_map() && s.w != MODEL) { sun = mix(1.0, relief(q.xz).z, 0.6); }
    let near = btm_picture_pixel(R_reach, vec2<i32>(at) / 16);
    if (near.r == 0.0) { return sun; }
    // turned from the sun: nothing else makes it darker
    if (s.w == MODEL && dot(n, SUN) <= -0.25) { return 0.0; }
    let way = SUN / length(SUN.xz);
    sun *= 1.0 - hidden(q + n * select(0.0, 1.5, s.w == MODEL), way, 420.0, 0.018 * shadow().y, 48, 0.0, tops_of(near));
    // a side turned from the sun is in its own shadow
    if (s.w == MODEL) { return min(sun, smoothstep(-0.25, 0.15, dot(n, SUN))); }
    // the ground is darker close to what stands on it
    return sun * (1.0 - 0.35 * cast_at(q.xz, 6.0628663).r);
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let s = shape_px(px(at));
    return vec4<f32>(sun_at(at, s), 0.0, 0.0, like(s.w, s.xy) / 255.0);
}
