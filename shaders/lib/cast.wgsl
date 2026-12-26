// The models that cast shadows: whether one stands at a place and its top, and whether one flies there and its top, each times how much of
// the place it covers. `r` is how wide the place is, in pixels.
fn cast_at(xz: vec2<f32>, r: f32) -> vec4<f32> {
    let t = cast_texel();
    return btm_picture_level(R_cast, xz / t, log2(max(r * 2.0 / t, 1.0)));
}

// How thick what flies is taken to be, in pixels: only its upper side is seen.
const FLYER = 6.0;

// How much of the way at `t` from a place is hidden by what flies: a thin plate at its top. It is apart from what stands, or a plane
// over a tank would be joined to it by a wall. A step may go past the plate: it is looked for as wide as the step is, and then read
// where the way meets it.
fn plate(from_: vec3<f32>, way: vec3<f32>, t: f32, step: f32, before: f32, wide: f32) -> f32 {
    let q = from_ + way * t;
    let near = cast_at(q.xz, max(max((t + before) * wide, 1.0), step));
    if (near.b <= 0.01) { return 0.0; }
    // of two at different heights the mean is neither's: no further off than the next step
    let t2 = clamp((near.a / near.b - 1.0 - from_.y) / way.y, max(t - step, 1.0), t + step);
    let r = max((t2 + before) * wide, 1.0);
    let p = from_ + way * t2;
    let f = cast_at(p.xz, r);
    if (f.b <= 0.01) { return 0.0; }
    // only one over the place: what flies doesn't shade its own upper side
    let over = smoothstep(3.0, 8.0, f.a / f.b - from_.y);
    return f.b * over * (1.0 - smoothstep(FLYER, FLYER * 2.0 + r, abs(f.a / f.b - p.y)));
}

// Whether nothing at all stands or flies within 32 pixels of a place: a texel of the field's last level is 32 of the first's each way, and
// of the four around the place each has a share. A thing of one texel alone is a thousandth of one, which these numbers still hold.
fn empty_at(xz: vec2<f32>) -> bool {
    let c = btm_picture_level(R_cast, xz / cast_texel(), 5.0);
    return c.r + c.b <= 0.0;
}

// How much of a light beyond is hidden from a place by the models, 0 to 1. `way` is the way to it, 1 long across the map; `far` how
// far to look; `wide` how fast the light's cone widens. Things are read as wide as the cone is there, so an edge near by is hard and
// one far off is soft. `before` is how far the light still goes after the place. `tops` is the highest of what stands around there and of
// what flies: past these nothing is looked for.
fn hidden(from_: vec3<f32>, way: vec3<f32>, far: f32, wide: f32, steps: i32, before: f32, tops: vec2<f32>) -> f32 {
    var most = 0.0;
    var t = 1.6;
    let size = cast_reach();
    let longer = work().x;
    let low = lowest_flying();
    // up to where the way is known to be empty, and where to look next. The steps are the same, but nothing is read there.
    var clear = 0.0;
    var look = 0.0;
    for (var i = 0; i < steps; i++) {
        if (t > far) { break; }
        let q = from_ + way * t;
        let past = vec2<f32>(q.y - 4.0 - t * 0.15) > tops;
        if (all(past) || most > 0.985 || any(q.xz < vec2<f32>(0.0)) || any(q.xz > size)) { break; }
        let r = max((t + before) * wide, 1.0);
        let step = max(1.7, t * 0.1 * longer);
        if (t >= look && r < 8.0) {
            look = t + 16.0;
            if (empty_at(from_.xz + way.xz * look)) {
                clear = t + 32.0;
                look = clear;
            }
        }
        // (what flies is looked for as far as the next step)
        if (r < 8.0 && t + select(step, 0.0, past.y) < clear) {
            t += step;
            continue;
        }
        // what stands is there from its top down
        if (!past.x) {
            let c = cast_at(q.xz, r);
            let edge = 0.8 + max(t * wide, 1.0);
            if (c.r > 0.01) { most = max(most, c.r * smoothstep(0.6, 0.6 + edge, c.g / c.r - q.y)); }
        }
        // and what flies only about its height
        if (!past.y && q.y + step * way.y + FLYER * 2.0 + r > low) { most = max(most, plate(from_, way, t, step, before, wide)); }
        t += step;
    }
    return most;
}
