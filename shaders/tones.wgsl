fn own_at(k: i32, c: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_tone, vec2<i32>(level_place(k)) + c); }

fn count_at(k: i32, c: vec2<i32>) -> f32 { return btm_picture_pixel(R_counts, vec2<i32>(level_place(k)) + c)[SEA]; }

fn clear(c: vec3<f32>) -> f32 {
    let most = top_of(c);
    return clamp((c.b - max(c.r, c.g)) / max(most, 0.01) * 5.0, 0.0, 1.0) * clamp((most - 0.07) * 16.0, 0.0, 1.0);
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let step = i32(btm_data(0).x);
    let k = level_of(step);
    let c = vec2<i32>(p.at - level_place(k));
    if (step == 0) {
        let s = shore_of(vec2<f32>(c));
        if (counts(s)[SEA] == 0.0) { return vec4<f32>(0.0); }
        let own = painted(vec2<f32>(c));
        return vec4<f32>(own, select(clamp(1.0 - (-s.y - 10.0) / 34.0, 0.0, 1.0), clear(own), SEA == 1));
    }
    if (step <= DOWN) {
        // of the four, by how much each counts
        let size = vec2<i32>(level_size(k - 1));
        var sum = vec4<f32>(0.0);
        var all_ = 0.0;
        for (var i = 0; i < 4; i++) {
            let q = c * 2 + vec2<i32>(i & 1, i >> 1u);
            if (any(q >= size)) { continue; }
            let w = count_at(k - 1, q);
            sum += own_at(k - 1, q) * w;
            all_ += w;
        }
        return select(vec4<f32>(0.0), sum / max(all_, 1.0e-12), all_ > 0.0);
    }
    // between the four nearest of the coarser cells; what there is of a cell's own is mostly its neighbours' too
    let size = vec2<i32>(level_size(k + 1));
    let at = clamp((vec2<f32>(c) - 0.5) / 2.0, vec2<f32>(0.0), vec2<f32>(size - 1));
    let a = vec2<i32>(at);
    let b = min(a + 1, size - 1);
    let f = fract(at);
    let below = mix(mix(own_at(k + 1, a), own_at(k + 1, vec2<i32>(b.x, a.y)), f.x), mix(own_at(k + 1, vec2<i32>(a.x, b.y)), own_at(k + 1, b), f.x), f.y);
    return mix(below, own_at(k, c), min(count_at(k, c), 1.0) * 0.4);
}
