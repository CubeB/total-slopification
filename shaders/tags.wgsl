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

// Whether one has the wider of its two discs, which then has light well past the other one's edge. A place under smoke or an explosion tells
// nothing of it, and one that is all under them is of the wider kind.
fn is_wide(l: vec4<f32>) -> bool {
    if (l.w == 0.0) { return false; }
    var lit = 0;
    var open = 0;
    for (var i = 0; i < 8; i++) {
        let a = (f32(i) + 0.5) * TAU / 8.0;
        let q = l.xy + vec2<f32>(cos(a), 0.85 * sin(a)) * l.w * select(0.3, 0.42, (i & 1) == 0);
        let over = btm_over(q);
        let light = over == BTM_LIGHT;
        lit += i32(light);
        open += i32(light || over != BTM_SMOKE && over != BTM_FLAME && over != BTM_SPARK && btm_kind(q) != BTM_BLAST);
    }
    return lit * 2 >= open;
}

// The part of the picture that is drawn (lib/part.wgsl), and which of the lights are wide, a bit for each: the first 16 of them and the others.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    var wide = vec2<f32>(0.0);
    for (var i = 0; i < thrown(); i++) {
        if (is_wide(btm_data(BEAMS + i32(also().w) + 1 + i))) { wide[i / 16] += f32(1u << u32(i % 16)); }
    }
    let c = side(corner) * 0.5 + 0.5;
    return BtmCorner(c * extent() * part(), vec4<f32>(wide, 0.0, 0.0), vec4<f32>(0.0), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> { return step_at(p.at / part(), vec2<u32>(p.a.xy + 0.5)); }

// Their light at a place: the game's picture of one has 32 rows, the brightest in its middle, with grain. The rows of all added up, and how many
// times as bright they make what is there.
fn thrown_at(at: vec2<f32>, wide: vec2<u32>) -> vec2<f32> {
    let first = BEAMS + i32(also().w);
    let place = floor(at);
    var sum = 0.0;
    var times = 1.0;
    for (var i = 1; i <= thrown(); i++) {
        let l = btm_data(first + i);
        let off = floor(l.xy + 0.5) - place;
        let half = floor(select(l.z, l.w, (wide[(i - 1) / 16] >> u32((i - 1) % 16) & 1u) != 0u) * 0.5);
        if (half <= 0.0 || dot(off, off) > half * half) { continue; }
        let grain = floor(fract(sin(dot(place + l.xy, vec2<f32>(12.9898, 78.233))) * 43758.547) * 10.0);
        let row = floor(32.0 * (sqrt(off.x * off.x + 1.33 * off.y * off.y) + grain) / half);
        let bright = clamp(32.0 - row, 0.0, 31.0);
        sum += bright;
        times *= 1.0 + bright / 30.0;
    }
    return vec2<f32>(sum, times);
}

// Whether it is so white at a place that nothing that flies is seen on it: from 24 rows to 60 on, each pixel by a number of its own.
const FAINT = 24.0;
const WHITE = 60.0;
fn too_white(at: vec2<f32>, wide: vec2<u32>) -> bool {
    let sum = thrown_at(at, wide).x;
    if (sum <= FAINT) { return false; }
    let p = vec2<f32>(px(at)) + btm_data(BEAMS + i32(also().w)).xy * detail();
    let own = fract(52.98292 * fract(0.06711056 * p.x + 0.00583715 * p.y));
    return sum > FAINT + floor(own * (WHITE - FAINT));
}

// Whether the white of a picture of an explosion is on ground that their light had made white before: then it changes nothing, and gives no light.
const ALL_WHITE = 0.96;
fn on_white(at: vec2<f32>, wide: vec2<u32>) -> bool {
    let c = btm_world(at);
    if (min(c.r, min(c.g, c.b)) < ALL_WHITE || thrown() == 0) { return false; }
    let ground = btm_map_colour(map_at(at)) * thrown_at(at, wide).y;
    return min(ground.r, min(ground.g, ground.b)) >= ALL_WHITE;
}

fn step_at(at: vec2<f32>, wide: vec2<u32>) -> vec4<f32> {
    var tag = u32(btm_sight(at));
    if (tag == 0u) { return vec4<f32>(0.0, 0.0, 0.0, 1.0); }
    let kind = btm_kind(at);
    let over = btm_over(at);
    if (kind == BTM_GROUND && over == 0) { tag |= 4u; }
    let model = is_model(at);
    let s = shape_px(px(at));
    if (model) { tag |= 32u; }
    // what smoke or another's light lies over shows other colours than its own, and gives no light
    let own = over == 0 || over == BTM_FLAME || over == BTM_SPARK;
    if (own && kind == BTM_SHOT) {
        tag |= 8u;
        if (on_beam(at)) { tag |= 16u; } else if (!model) { tag |= 64u; }
    }
    if (own && kind == BTM_BLAST && !on_white(at, wide)) { tag |= 72u; }
    if (over == BTM_FLAME) { tag |= 72u; }
    if (over == BTM_SPARK) { tag |= 8u; }
    // (light that falls on what stands on the ground lies over it: where nothing does, there is none)
    let bare = (kind == BTM_GROUND || kind == BTM_FEATURE) && (over == 0 || over == BTM_SHADOW || over == BTM_FOAM);
    if (!bare && too_white(at, wide)) { tag |= 128u; }
    return vec4<f32>(f32(tag) / 255.0, like(s.w, s.xy) / 255.0, f32((tag & 8u) >> 3u), 1.0);
}
