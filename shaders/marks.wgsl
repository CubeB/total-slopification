// Marks pressed into the ground: how deep, and the light on the rim. Columns: ax, ay, bx, by, half width, phase, alpha; the call's number
// is the kind: 0 a tread, 1 a wheel, 2 a foot, 3 a crater, whose middle is a. The picture's fourth number is 1 where any is (land.wgsl). A corner has its place along from a and across; the length,
// half width, phase and alpha; the way to the sun, along and across, and the kind.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let a = vec2<f32>(col(r, 0), col(r, 1)) - frame();
    let half = col(r, 4);
    let alpha = clamp(col(r, 6), 0.0, 1.0);
    let c = side(corner);
    let sun = vec2<f32>(-0.954, 0.298);
    if (r.kind == 3.0) {
        let at = c * half * CRATER;
        return BtmCorner((a + at) * finest(), vec4<f32>(at, 0.0, 0.0), vec4<f32>(0.0, half, 0.0, alpha), vec4<f32>(sun, 3.0, 0.0));
    }
    let d = vec2<f32>(col(r, 2), col(r, 3)) - frame() - a;
    let l = length(d);
    let along = select(vec2<f32>(1.0, 0.0), d / max(l, 0.001), l > 0.001);
    let across = vec2<f32>(-along.y, along.x);
    let at = vec2<f32>(select(l + 2.0, -2.0, c.x < 0.0), c.y * (half + 2.0));
    return BtmCorner((a + along * at.x + across * at.y) * finest(), vec4<f32>(at, 0.0, 0.0), vec4<f32>(l, half, col(r, 5), alpha), vec4<f32>(dot(sun, along), dot(sun, across), r.kind, 0.0));
}

fn oval(p: vec2<f32>, mid: vec2<f32>, r: vec2<f32>) -> f32 {
    let q = (p - mid) / max(r, vec2<f32>(0.4));
    return 1.0 - smoothstep(0.65, 1.25, length(q));
}

fn pressed(at: vec2<f32>, how: vec4<f32>, kind: f32) -> f32 {
    let v = abs(at.y);
    if (kind == 2.0) {
        // a sole and a heel
        let sole = oval(at, vec2<f32>(how.x * 0.66, 0.0), vec2<f32>(how.x * 0.36, how.y));
        let heel = oval(at, vec2<f32>(how.x * 0.14, 0.0), vec2<f32>(how.x * 0.18, how.y * 0.75));
        return max(sole, heel);
    }
    let in_ = (1.0 - smoothstep(how.y - 0.6, how.y + 0.6, v)) * smoothstep(-0.5, 0.5, at.x) * (1.0 - smoothstep(how.x - 0.5, how.x + 0.5, at.x));
    if (kind == 1.0) { return in_ * (0.6 + 0.25 * bump(v, how.y * 0.5)); }
    // the tread's bars
    let bar = 0.5 + 0.5 * cos((how.z + at.x) * TAU / 3.0);
    let edge = bump(v - how.y * 0.72, max(how.y * 0.22, 0.7));
    return in_ * (0.34 + 0.22 * bar + 0.20 * edge);
}

// A crater's part of the marks: dark where it is burnt or turned from the sun, and light on what faces it.
fn crater(at: vec2<f32>, pos: vec2<f32>, radius: f32) -> vec2<f32> {
    let m = map_at(pos);
    let slope = dish_slope(at, m, radius);
    let sun = normalize(SUN);
    let facing = dot(normalize(vec3<f32>(-slope.x, 1.0, -slope.y)), sun) / sun.y - 1.0;
    let r = length(at) / radius;
    let grain = noise(m * 0.021);
    // soot in the bowl, and rays of it thrown out
    let way = at / max(length(at), 0.01);
    let ray = noise(way * 0.33 + (m - at) * 0.0007);
    let rays = smoothstep(0.46, 0.78, ray.x * 0.7 + ray.w * 0.3) * smoothstep(0.55, 0.95, r) * (1.0 - smoothstep(1.0, 2.2, r + (grain.x - 0.5) * 0.5));
    let soot = (1.0 - smoothstep(0.35, 1.45, r + (grain.y - 0.5) * 0.5)) * (0.30 + 0.22 * grain.z);
    let dark = soot + rays * 0.42 + clamp(-facing, 0.0, 1.0) * 0.72;
    return vec2<f32>(min(dark, 0.94), min(max(facing, 0.0) * 2.0, 1.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let here = p.at / finest();
    if (!is_ground(px(here))) { return vec4<f32>(0.0); }
    let kind = round(p.c.z);
    if (kind == 3.0) { return vec4<f32>(crater(p.a.xy, here, max(p.b.y, 1.0)) * p.b.w, 0.0, 1.0); }
    let deep = pressed(p.a.xy, p.b, kind);
    // the wall of the mark that faces the sun is the one away from it: it is deeper on its sunny side
    let rim = max(pressed(p.a.xy + p.c.xy * 1.3, p.b, kind) - deep, 0.0);
    return vec4<f32>(vec2<f32>(deep * 0.65, rim * 0.5) * p.b.w, 0.0, 1.0);
}
