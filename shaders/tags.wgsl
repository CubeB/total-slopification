// What each pixel is to the effects, in a byte (lib/tags.wgsl), and what it shows and how it faces, in another (lib/seen.wgsl). The beams' ends are after the numbers of the frame, and after these where
// the view is in the frame and the explosions that throw light: the middle of each and how wide its disc is, as one of two kinds or the other.
fn on_beam(at: vec2<f32>) -> bool {
    for (var i = 0; i < i32(also().w); i++) {
        let b = btm_data(BEAMS + i);
        let d = b.zw - b.xy;
        let t = clamp(dot(at - b.xy, d) / max(dot(d, d), 0.01), 0.0, 1.0);
        let off = at - b.xy - d * t;
        if (dot(off, off) < 4.0) { return true; }
    }
    return false;
}

// How wide the disc of one is. Where that isn't known, the wider kind has light well past the other one's edge.
fn disc(l: vec4<f32>) -> f32 {
    if (l.w == 0.0) { return l.z; }
    let far = l.w * 0.4;
    var n = 0;
    for (var i = 0; i < 4; i++) {
        let way = array<vec2<f32>, 4>(vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 0.8), vec2<f32>(-1.0, 0.0), vec2<f32>(0.0, -0.8))[i];
        n += i32(btm_over(l.xy + way * far) == BTM_LIGHT);
    }
    return select(l.z, l.w, n >= 2);
}

// Whether their light is so white at a place that nothing that flies is seen on it. The game's picture of one has 32 rows, the brightest in its
// middle, with grain; added up they hide a pixel from 24 rows to 60 on, each pixel by a number of its own.
const FAINT = 24.0;
const WHITE = 60.0;
fn too_white(at: vec2<f32>) -> bool {
    let first = BEAMS + i32(also().w);
    let place = floor(at);
    var sum = 0.0;
    for (var i = 1; i <= thrown(); i++) {
        let l = btm_data(first + i);
        let off = floor(l.xy + 0.5) - place;
        if (dot(off, off) > 10000.0) { continue; }
        let half = floor(disc(l) * 0.5);
        if (half <= 0.0) { continue; }
        let grain = floor(fract(sin(dot(place + l.xy, vec2<f32>(12.9898, 78.233))) * 43758.547) * 10.0);
        let row = floor(32.0 * (sqrt(off.x * off.x + 1.33 * off.y * off.y) + grain) / half);
        sum += clamp(32.0 - row, 0.0, 31.0);
    }
    if (sum <= FAINT) { return false; }
    let p = vec2<f32>(px(at)) + btm_data(first).xy * detail();
    let own = fract(52.98292 * fract(0.06711056 * p.x + 0.00583715 * p.y));
    return sum > FAINT + floor(own * (WHITE - FAINT));
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    var tag = u32(btm_sight(at));
    if (tag == 0u) { return vec4<f32>(0.0, 0.0, 0.0, 1.0); }
    let kind = btm_kind(at);
    let over = btm_over(at);
    if (kind == BTM_GROUND && over == 0) { tag |= 4u; }
    let model = is_model(at);
    let s = shape_px(px(at));
    if (model) { tag |= 32u; }
    if (kind == BTM_SHOT) {
        tag |= 8u;
        if (on_beam(at)) { tag |= 16u; } else if (!model) { tag |= 64u; }
    }
    if (kind == BTM_BLAST) { tag |= 72u; }
    if (over == BTM_FLAME) { tag |= 72u; }
    if (over == BTM_SPARK) { tag |= 8u; }
    if ((over == BTM_LIGHT || over == BTM_SMOKE) && too_white(at)) { tag |= 128u; }
    return vec4<f32>(f32(tag) / 255.0, like(s.w, s.xy) / 255.0, 0.0, 1.0);
}
