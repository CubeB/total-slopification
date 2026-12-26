// The light of the caustics on the bed, and how dark the bed is.

// A filament over an edge `e` pixels away: a bright thread a pixel or two wide, which is as thin as can move without a shimmer, in a
// faint halo. Red falls off first, so that the halo is of the water's colour.
fn filament(e: f32) -> vec3<f32> {
    return 0.62 * exp(-e * e * vec3<f32>(1.5, 1.15, 1.0)) + 0.17 * exp(-e * vec3<f32>(0.75, 0.52, 0.45));
}

fn bed_at(at: vec2<f32>) -> f32 { return btm_picture(R_bed, held_in(at)).r; }

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let m = map_at(at);
    let s = shore(m);
    let t = btm_view.time;
    let w = water_of();
    let rich = work().y != 0.0;
    let wet = smoothstep(-1.0, 1.5, s.x);
    let slope = slope_at(at, wet);
    // the shadows on the bed, seen through the waves: these bend them the more the deeper the bed is
    var dark = 0.0;
    if (shadow().z != 0.0) {
        let ripple = sin(m.yx * vec2<f32>(0.21, 0.17) + t * vec2<f32>(1.3, 1.1)) + 0.6 * sin(m.xy * vec2<f32>(0.13, 0.19) - t * vec2<f32>(0.9, 1.2));
        dark = bed_at(at + (ripple * 0.9 - slope * 5.0) * clamp(s.y / 20.0, 0.0, 1.6));
    }
    if (s.x < -RUN_UP - 8.0) { return vec4<f32>(0.0, 0.0, 0.0, dark); }
    let here = water_at(at);
    let far = far_out(soft_shore(m, s));
    var light = vec3<f32>(0.0);
    // caustics: sharp in the shallows, wide and faint where it is deep
    if (w.caustics > 0.0 && wet > 0.0) {
        // two fine webs that drift over each other, and a larger faint one under them
        let cell = max(w.cell, 6.0);
        var sway = (noise(m / 410.0).xy - 0.5) * 30.0 + slope * 4.0;
        if (rich) { sway += (noise(m / 120.0 + t * 0.008).zy - 0.5) * 7.0; }
        let turned = vec2<f32>(0.809 * m.x - 0.588 * m.y, 0.588 * m.x + 0.809 * m.y);
        let ea = web_at((m + sway + vec2<f32>(4.0, 2.2) * t) / cell).r * cell * 0.5;
        let eb = web_at((turned - sway - vec2<f32>(2.8, -3.6) * t) / (cell * 1.31)).g * cell * 0.655;
        // each web is strong where a slow field says so, so that one gives way to the other, and a quicker one flickers
        let turn = noise(m / 340.0 + vec2<f32>(t * 0.011, -t * 0.007));
        let flicker = noise(m / 71.0 + vec2<f32>(t * 0.07, t * 0.055));
        var web = filament(ea) * smoothstep(0.18, 0.62, turn.x) * (0.45 + 1.1 * flicker.y);
        web += filament(eb) * (1.0 - smoothstep(0.30, 0.75, turn.x)) * (0.40 + 1.0 * flicker.z);
        if (rich) {
            let wide = vec2<f32>(0.914 * m.x + 0.407 * m.y, -0.407 * m.x + 0.914 * m.y);
            let ec = web_at((wide + sway * 1.6 + vec2<f32>(-1.9, 2.6) * t) / (cell * 2.6)).r * cell * 1.3;
            web += filament(ec * 0.45) * 0.22 * (0.4 + turn.z);
        }
        // Bright where the water is shallow, and next to none over the deep. Large patches that drift have less or none.
        let drift = noise(m / 830.0 + vec2<f32>(t * 0.0035, -t * 0.002)).x * 0.6 + noise(m / 370.0 + vec2<f32>(-t * 0.005, t * 0.004)).w * 0.4;
        let patches = 0.10 + 1.15 * smoothstep(0.38, 0.60, drift);
        let amount = web * w.caustics * patches * mix(0.95, 0.05, far) * smoothstep(0.0, 5.0, s.x) * wet * (1.0 - 0.92 * smoothstep(0.05, 0.6, dark));
        // held as it grows: more of it fills the web in and doesn't whiten it
        light = amount / (1.0 + 0.45 * amount);
        // the deep has a slow swell in place of the web: broad bands, lighter and darker, that bend and fade
        let v = noise(m / 1300.0 + t * 0.002).xy - 0.5;
        let a = vec2<f32>(0.86 * m.x + 0.51 * m.y, 0.86 * m.y - 0.51 * m.x) + v * 130.0;
        let b = noise(vec2<f32>(a.x / 330.0 - t * 0.018, a.y / 1150.0)).x + noise(vec2<f32>(a.x / 145.0 - t * 0.026, a.y / 560.0 + 0.4)).z * 0.55 - 0.775;
        light += vec3<f32>(0.22, 0.26, 0.30) * b * far * min(0.55 + 0.45 * w.caustics, 1.4);
    }
    // the air under foam makes the water lighter around it
    if (here.y > 0.003) { light += vec3<f32>(0.10, 0.34, 0.36) * min(here.y, 0.8) * wet; }
    return vec4<f32>(light, dark);
}
