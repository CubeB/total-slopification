// The waves that roll in to the coasts: the water's height in pixels, and foam from 0 to 1 and more.
fn step_at(at: vec2<f32>) -> vec4<f32> {
    let m = map_at(at);
    let s = shore(m);
    let w = water_of();
    let reach = max(w.reach, 8.0);
    if (w.surf <= 0.0 || s.x < -RUN_UP - 4.0 || s.x > reach + 8.0) { return vec4<f32>(0.0); }
    let t = btm_view.time;
    let coarse = noise(m / 620.0);
    let fine = noise(m / 97.0 + vec2<f32>(0.0, t * 0.006));
    let open = btm_picture(R_open, clamp(m / open_step(), vec2<f32>(0.5), ceil(btm_map_size() / open_step()) - 0.5)).r;
    let power = w.surf * mix(0.12, 1.0, open);
    let d = s.x + (fine.x - 0.5) * 9.0 + (noise(m / 31.0).y - 0.5) * 2.5;
    // Waves are nearer to each other, and slower, close to the shore. A wave is a band of `q` between two whole numbers, its
    // steep front on the shore's side.
    let along = (coarse.x + coarse.y) * 2.6 + fine.z * 0.35;
    let q = 2.6 * pow(clamp(d, 0.0, reach) / reach, 0.8) + t / 4.6 + along;
    let k = floor(q);
    let f = q - k;
    let part = smoothstep(0.36, 0.60, noise(m / 390.0 + vec2<f32>(k * 0.37, k * 0.61)).z);
    let near = smoothstep(reach, reach * 0.3, d);
    let crest = smoothstep(0.0, 0.26, f) * (1.0 - smoothstep(0.26, 0.85, f));
    let on_water = smoothstep(-1.0, 3.0, d);
    let height = crest * near * (0.35 + 0.65 * part) * on_water * power * 3.6;
    let breaking = smoothstep(reach * 0.55, reach * 0.16, d + (fine.y - 0.5) * reach * 0.25) * part;
    let front = smoothstep(0.08, 0.17, f) * (1.0 - smoothstep(0.22, 0.38, f));
    let wash = smoothstep(0.14, 0.24, f) * (1.0 - smoothstep(0.3, 0.95, f));
    var foam = breaking * on_water * (front * 0.95 + wash * 0.5);
    // the wave that reaches the shore runs up it and back, and leaves lace that dissolves
    let q0 = t / 4.6 + along;
    let part0 = smoothstep(0.30, 0.60, noise(m / 390.0 + vec2<f32>(floor(q0) * 0.37, floor(q0) * 0.61)).z);
    let f0 = q0 - floor(q0);
    let run = sin(3.14159 * pow(f0, 0.55)) * (0.35 + 0.65 * part0);
    let flat_shore = 1.0 - smoothstep(6.0, 14.0, -s.y);
    let edge = -RUN_UP * run * flat_shore + 1.0;
    let line = bump(d - edge - 1.2, 1.5) * (0.35 + 0.65 * run);
    let lace = smoothstep(edge - 0.5, edge + 1.5, d) * (1.0 - smoothstep(edge + 4.0, edge + 15.0, d)) * (1.0 - f0) * 0.6;
    foam = max(foam, (line + lace) * (0.45 + 0.55 * part0));
    return vec4<f32>(height, foam * power, 0.0, 0.0);
}
