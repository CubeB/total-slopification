// What takes effects and what gives light, as tags.wgsl puts it down: how well a pixel is seen (0 to 2), 4 where it is the terrain's own,
// 8 where it gives light, 16 for a beam, 32 where it is a model, 64 for a picture of an explosion, a flame or a shell, 128 where explosions throw so much light that nothing shows on it.
fn mask_at(p: vec2<i32>) -> u32 {
    if (any(p < vec2<i32>(0)) || any(p >= px(btm_view.size))) { return 0u; }
    return u32(btm_picture_pixel(R_tags, p).r * 255.0 + 0.5);
}

// Whether any of the pixels from `p` on gives light, in a square of `side` of them each way, an even number. The third number of the tags is 1
// where one does, and a read between four pixels has a share of each.
fn any_gives(p: vec2<i32>, side: i32) -> bool {
    let n = side / 2;
    for (var i = 0; i < n * n; i++) {
        let q = vec2<f32>(p + 2 * vec2<i32>(i % n, i / n)) + 1.0;
        if (btm_picture(R_tags, q / btm_view.scale).b > 0.0) { return true; }
    }
    return false;
}

// What a pixel shows, and how it faces (lib/seen.wgsl).
fn shown_at(p: vec2<i32>) -> f32 { return round(btm_picture_pixel(R_tags, p).g * 255.0); }

fn ground_at(p: vec2<i32>) -> bool {
    let m = mask_at(p);
    return (m & 4u) != 0u && (m & 3u) != 0u;
}

// The terrain's own pixel, with most of its neighbours the terrain's too.
fn is_ground(p: vec2<i32>) -> bool {
    if (!ground_at(p)) { return false; }
    let k = fine();
    return u32(ground_at(p + vec2<i32>(k, 0))) + u32(ground_at(p - vec2<i32>(k, 0)))
        + u32(ground_at(p + vec2<i32>(0, k))) + u32(ground_at(p - vec2<i32>(0, k))) >= 2u;
}
