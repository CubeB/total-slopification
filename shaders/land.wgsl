// Water and grass: caustics in the shallows, a slow swell over the deep, foam where the waves come in, and wind that runs over the grass.
// The interface: btm's specs/client-lua.md, section 4.16. btm adds the btm_ names.

const TAU: f32 = 6.2831853;

// A number from 0 to 1 for each whole place, the same on every adapter.
fn hash(p: vec2<f32>) -> vec2<f32> {
    var v = vec2<u32>(vec2<i32>(p)) * 1664525u + 1013904223u;
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    return vec2<f32>(v & vec2<u32>(0xffffu)) / 65535.0;
}

// Two soft noises from 0 to 1, about 1 unit wide.
fn noise(p: vec2<f32>) -> vec2<f32> {
    let i = floor(p);
    let f = p - i;
    let s = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2<f32>(1.0, 0.0)), s.x), mix(hash(i + vec2<f32>(0.0, 1.0)), hash(i + vec2<f32>(1.0, 1.0)), s.x), s.y);
}

fn two(v: f32) -> vec2<f32> {
    let i = u32(v);
    return vec2<f32>(f32(i >> 12u), f32(i & 4095u));
}

// How far a place is from the nearest border between cells that sway: the bright threads that waves throw on the bed.
fn web(p: vec2<f32>, t: f32) -> f32 {
    let base = floor(p);
    var f1 = 9.0;
    var f2 = 9.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            let c = base + vec2<f32>(f32(i), f32(j));
            let h = hash(c);
            let d = length(c + 0.5 + 0.42 * sin(t * (0.8 + 0.9 * h.yx) + TAU * h) - p);
            f2 = min(f2, max(f1, d));
            f1 = min(f1, d);
        }
    }
    return f2 - f1;
}

fn filament(e: f32) -> vec3<f32> {
    return 0.62 * exp(-e * e * vec3<f32>(1.5, 1.15, 1.0)) + 0.17 * exp(-e * vec3<f32>(0.75, 0.52, 0.45));
}

fn green(c: vec3<f32>) -> f32 {
    let g = max(c.g, 0.004);
    return smoothstep(-0.02, 0.07, (g - c.r) / g) * smoothstep(0.08, 0.24, (g - c.b) / g) * smoothstep(0.03, 0.09, g);
}

fn water(day: vec3<f32>, m: vec2<f32>, deep: f32) -> vec3<f32> {
    // the caustics' strength and the size of a cell; the surf's strength and how far out it starts
    let how = btm_data(0);
    let t = btm_view.time;
    let far = smoothstep(14.0, 60.0, deep);
    var light = vec3<f32>(0.0);
    if (how.x > 0.0) {
        let cell = max(how.y, 6.0);
        let sway = (noise(m / 41.0) - 0.5) * 14.0;
        let drift = noise(m / 97.0 + vec2<f32>(t * 0.03, -t * 0.02));
        if (far < 0.98) {
            let turned = vec2<f32>(0.809 * m.x - 0.588 * m.y, 0.588 * m.x + 0.809 * m.y);
            // each web is strong where a slow field says so, so that one gives way to the other
            let much = smoothstep(vec2<f32>(0.25), vec2<f32>(0.65), drift);
            var threads = vec3<f32>(0.0);
            if (much.x > 0.02) { threads += filament(web((m + sway + vec2<f32>(4.0, 2.2) * t) / cell, t) * cell * 0.5) * much.x; }
            if (much.y > 0.02) { threads += filament(web((turned - sway - vec2<f32>(2.8, -3.6) * t) / (cell * 1.31) + 77.0, t * 1.13) * cell * 0.655) * much.y; }
            let amount = threads * how.x * (1.0 - 0.95 * far) * smoothstep(0.0, 5.0, deep) * 0.8;
            light += amount / (1.0 + 0.45 * amount);
        }
        // the swell: broad bands that bend and fade
        let a = vec2<f32>(0.86 * m.x + 0.51 * m.y, 0.86 * m.y - 0.51 * m.x) + sway * 3.0;
        let b = noise(vec2<f32>(a.x / 62.0 - t * 0.12, a.y / 190.0)).x + noise(vec2<f32>(a.x / 27.0 - t * 0.17, a.y / 95.0)).y * 0.55 - 0.775;
        light += vec3<f32>(0.22, 0.26, 0.30) * b * far * min(0.55 + 0.45 * how.x, 1.4);
    }
    var c = 1.0 - (1.0 - day) * exp(-(day * 0.9 + 0.12) * light);
    if (how.z > 0.0) {
        // Waves that come in: the depth stands for how far out a place is.
        let reach = max(how.w * 0.22, 6.0);
        let bent = deep + (noise(m / 37.0).x - 0.5) * 7.0;
        let phase = fract(bent / reach + t * 0.11);
        // a crest is broken into pieces that come and go, and trails off behind
        let crest = smoothstep(0.35, 0.70, noise(m / 26.0 + vec2<f32>(t * 0.05, -t * 0.04)).y);
        let line = smoothstep(0.45, 0.96, phase) * (1.0 - smoothstep(0.96, 1.0, phase)) * (1.0 - smoothstep(reach * 0.5, reach * 1.6, deep)) * crest;
        let edge = 1.0 - smoothstep(0.5, 3.5, deep + sin(t * 0.9 + bent) * 1.2);
        let bubbles = noise(m / 3.1 + vec2<f32>(t * 0.2, 0.0)).x * 0.6 + noise(m / 9.0).y * 0.4;
        let foam = smoothstep(0.30, 0.75, max(line, edge * 0.8) * (0.45 + 0.9 * bubbles)) * how.z;
        c = mix(c, vec3<f32>(0.90, 0.96, 0.98), foam * 0.75);
    }
    return c;
}

fn grass(day: vec3<f32>, at: vec2<f32>, m: vec2<f32>) -> vec3<f32> {
    let much = green(day);
    // the wind's strength and way, and how many gusts there are
    let wind = btm_data(1);
    if (much < 0.01 || wind.x + wind.w == 0.0) { return day; }
    var push = vec2<f32>(0.0);
    for (var i = 0; i < i32(wind.w); i++) {
        let v = btm_data(2 + i);
        let size = two(v.z);
        let off = at - v.xy;
        let r = length(off);
        let x = (r - size.x) / max(size.y, 1.0);
        if (abs(x) >= 1.0 || r < 0.01) { continue; }
        // steep in front, and long behind
        push += off / r * v.w * select((1.0 - x * x) * (1.0 - x * x), 1.0 - smoothstep(0.0, 0.7, x), x > 0.0);
    }
    let hard = length(push);
    let q = m - push * min(1.0, 2.0 / max(hard, 0.001)) * 46.0;
    let way = wind.yz;
    let s = vec2<f32>(dot(q, way), dot(q, vec2<f32>(-way.y, way.x)));
    let big = noise(vec2<f32>((s.x - btm_view.time * 74.0) / 95.0, s.y / 170.0));
    let ripple = noise(vec2<f32>((s.x - btm_view.time * 98.0) / 34.0, s.y / 88.0) + big);
    let wave = (big.x - 0.5) * 1.7 + (ripple.y - 0.5) * 1.5;
    let grain = hash(floor(m));
    let light = (smoothstep(0.02, 0.42, wave) - 0.75 * smoothstep(0.02, 0.5, -wave)) * min(wind.x, 2.0) * 0.15 + (1.0 - exp(-hard * 1.1)) * 0.3;
    return day * (1.0 + light * (0.55 + 0.9 * grain.x) * much);
}

fn effect(at: vec2<f32>) -> vec3<f32> {
    let day = btm_world(at);
    if (btm_count() == 0 || all(day == vec3<f32>(0.0))) { return day; }
    let deep = btm_view.sea - btm_height(at);
    // nothing on the map before the view's corner, so that no place is below 0
    let m = at + floor(btm_view.camera);
    if (deep > 0.0) { return water(day, m, deep); }
    return grass(day, at, m);
}
