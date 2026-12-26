// Whether a picture of an explosion hides what flies at a pixel: how far off either is isn't known, so the explosion is the nearer one.
// Most of the pixels around are to be its own: those spread along its edge hide nothing, and a gap in it shows nothing.
fn in_blast(p: vec2<i32>) -> bool {
    var n = 0u;
    for (var i = 0; i < 9; i++) { n += (mask_at(p + vec2<i32>(i % 3 - 1, i / 3 - 1) * fine()) >> 6u) & 1u; }
    return n > 4u;
}

// How well what flies at the height `h` is seen at a pixel: 0 behind a model that is higher there, which is nearer to the eye.
fn flying_seen(p: vec2<i32>, h: f32) -> u32 {
    let tag = mask_at(p);
    let seen = tag & 3u;
    if (seen == 0u || (tag & 128u) != 0u || in_blast(p)) { return 0u; }
    let at = mid(p);
    return select(seen, 0u, btm_height(at) > h + 2.0 && is_model(at));
}
