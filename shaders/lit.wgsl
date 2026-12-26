// How much of each of the lights that cast shadows is hidden, a number for each. The shapes are tiles of the view for each light: one is drawn only
// where something stands or flies between it and the light, or a model shows in it.
const TILE = 32.0;
const FAR_LEVEL = 5.0;

// Whether anything may be in the way from a tile, whose middle this is, to a light. The field's last level has a share of all that is within half of
// its texel of a place, so places that far apart find it all: along the way, and to its sides as wide as the tile and the light's cone are there.
fn between(mid_: vec2<f32>, low: f32, high: f32, light: vec3<f32>) -> bool {
    let near = vec2<f32>(mid_.x, mid_.y + low * 0.5);
    let far = vec2<f32>(mid_.x, mid_.y + high * 0.5);
    let apart = cast_texel() * 16.0;
    let way = light.xz - (near + far) * 0.5;
    let long = length(way);
    let along = way / max(long, 0.01);
    let across = vec2<f32>(-along.y, along.x);
    let half = TILE * 0.75 + length(far - near) * 0.5;
    let steps = i32(ceil((long + half) / apart)) + 1;
    for (var i = 0; i < steps; i++) {
        let t = f32(i) * apart - half;
        let wide = half + max(t, 0.0) * 0.036 * shadow_soft() + 4.0;
        let beside = i32(ceil(wide / apart));
        for (var k = -beside; k <= beside; k++) {
            let c = btm_picture_level(R_cast, ((near + far) * 0.5 + along * t + across * f32(k) * apart) / cast_texel(), FAR_LEVEL);
            if (c.r + c.b > 0.0) { return true; }
        }
    }
    return false;
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let columns = i32(ceil(btm_view.size.x / TILE));
    let tiles = columns * i32(ceil(btm_view.size.y / TILE));
    let at = lamp(shape / tiles);
    let first = vec2<f32>(f32(shape % tiles % columns), f32(shape % tiles / columns)) * TILE;
    let nothing = BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
    let mid_ = first + TILE * 0.5;
    let off = abs(mid_ - vec2<f32>(at.x, at.z - at.y * 0.5)) - TILE * 0.5;
    if (any(off > vec2<f32>(1.0, 1.12) * at.w)) { return nothing; }
    // what shows there, a little past the tile too, so that a model that only begins in it is found
    var low = 4000.0;
    var high = 0.0;
    var drawn = false;
    for (var i = 0; i < 49; i++) {
        let q = first + (vec2<f32>(f32(i % 7), f32(i / 7)) - 1.0) * TILE * 0.25;
        let s = shape_px(px(held_in(q)));
        low = min(low, s.z);
        high = max(high, s.z);
        drawn = drawn || s.w == MODEL;
    }
    if (!drawn && !between(mid_, low, high, at.xyz)) { return nothing; }
    return BtmCorner(min(first + (side(corner) * 0.5 + 0.5) * TILE, btm_view.size) * part(), at, btm_data(shape / tiles * 2 + 1), vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let at = p.at / part();
    let s = shape_px(px(at));
    let q = point_of(at, s.z);
    let to = p.a.xyz - q;
    let v = lit_by(s, to, p.a.w);
    var out = vec4<f32>(0.0);
    if (v.x + v.y > 0.004) {
        let across = max(length(to.xz), 0.5);
        // up to a little short of the light, which the thing that gives it may stand around
        let n = normal_of(s);
        out[i32(p.b.w + 0.5) - 1] = hidden(q + n * 1.5, to / across, across - 7.0, 0.036 * shadow_soft(), 22, 0.0, tops()) * shadow_strong();
    }
    return out;
}
