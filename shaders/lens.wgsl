// The lens: flares of what is bright, then the colours of the whole picture, and a flash over it.
// The interface: btm's specs/client-lua.md, section 4.16. btm adds the btm_ names.

fn three(v: f32) -> vec3<f32> {
    let i = u32(v);
    return vec3<f32>(f32(i >> 16u), f32((i >> 8u) & 255u), f32(i & 255u));
}

fn luma(c: vec3<f32>) -> f32 {
    return dot(c, vec3<f32>(0.3, 0.59, 0.11));
}

// The opening of the lens, six-sided, with a lighter edge; red, green and blue are of a little different sizes.
fn ghost(p: vec2<f32>) -> vec3<f32> {
    if (dot(p, p) > 1.2) { return vec3<f32>(0.0); }
    let q = abs(p);
    let hex = max(q.x * 0.866 + q.y * 0.5, q.y) * vec3<f32>(1.0, 1.06, 1.13);
    return (1.0 - smoothstep(vec3<f32>(0.80), vec3<f32>(0.92), hex)) * (0.45 + 0.55 * smoothstep(vec3<f32>(0.35), vec3<f32>(0.86), hex));
}

fn flare(at: vec2<f32>, from_: vec2<f32>, size: f32) -> vec3<f32> {
    let p = (at - from_) / size;
    var v = vec3<f32>(0.0);
    let split = vec3<f32>(1.0, 1.035, 1.075);
    let r = length(p);
    if (r < 1.0) {
        // the star: a hot core, a soft veil, and rays
        let a = atan2(p.y, p.x) + 0.26;
        let long = pow(abs(cos(a * 3.0)), 90.0);
        let fine = pow(abs(cos(a * 11.0 + sin(a * 5.0) * 1.3)), 24.0) * (0.55 + 0.45 * sin(a * 7.0));
        let q = r * split;
        v = exp(-q * q * 110.0) * 1.8 + exp(-q * 8.0) * 0.5 + (long * exp(-q * 3.0) * 1.5 + fine * exp(-q * 5.5) * 0.9) * smoothstep(0.0, 0.06, r);
        v *= 1.0 - smoothstep(0.6, 1.0, r);
    }
    // the streak
    if (abs(p.x) < 2.2 && abs(p.y) < 0.2) {
        let y = p.y * p.y / 0.0225;
        v += exp(-y * 26.0) * 0.7 * pow(max(1.0 - abs(p.x) / 2.2 * split, vec3<f32>(0.0)), vec3<f32>(2.6));
    }
    // ghosts, on the line through the middle of the view
    let mid = btm_view.size * 0.5;
    let line = mid - from_;
    v += ghost((at - mid - line * 0.45) / (size * 0.16)) * 0.12;
    v += ghost((at - mid - line * 1.30) / (size * 0.30)) * 0.07;
    v += ghost((at - mid + line * 0.35) / (size * 0.22)) * 0.08;
    return v;
}

fn effect(at: vec2<f32>) -> vec3<f32> {
    var c = btm_world(at);
    if (btm_count() == 0) { return c; }
    // how far the colours turn, their saturation, and how many flares; then the flash
    let how = btm_data(0);
    var add = vec3<f32>(0.0);
    for (var i = 0; i < i32(how.z); i++) {
        // the place, the size, and strength and colour
        let v = btm_data(2 + i);
        let size = floor(v.z);
        add += flare(at, v.xy, size) * three(v.w) / 64.0;
    }
    let top = max(add.r, max(add.g, add.b));
    if (top > 0.0) { c = 1.0 - (1.0 - c) * exp(-add / (1.0 + 0.55 * top)); }
    if (how.x != 0.0 || how.y != 1.0) {
        let k = vec3<f32>(0.57735027);
        c = c * cos(how.x) + cross(k, c) * sin(how.x) + k * dot(k, c) * (1.0 - cos(how.x));
        c = mix(vec3<f32>(luma(c)), c, how.y);
    }
    let flash = btm_data(1);
    return mix(c, flash.rgb, clamp(flash.a, 0.0, 1.0));
}
