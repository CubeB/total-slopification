// The lights. Each is two values: its place, height and radius; its colour, and from 1 to 4 when it casts shadows. A corner has its place on
// the map's axes and its radius, and the second value. They are drawn in a part of the picture, by how fine they are to be in this frame.
fn part() -> f32 { return dense() / btm_view.scale; }

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let at = btm_data(shape * 2);
    // A light is as large as what gives it: one at the ground is a ball that stands out of it.
    let up = 5.0 + at.w * 0.10;
    // a ball's picture is a little higher than wide, as a row is half a step up
    let off = side(corner) * vec2<f32>(1.0, 1.12) * at.w - vec2<f32>(0.0, up * 0.5);
    return BtmCorner((at.xy + off) * part(), vec4<f32>(at.x, at.z + up, at.y + at.z * 0.5, at.w), btm_data(shape * 2 + 1), vec4<f32>(0.0));
}

// How much falls on the surface at a pixel, and how much it throws back like a mirror, with no shadow in the way.
fn lit_by(s: vec4<f32>, to: vec3<f32>, radius: f32) -> vec2<f32> {
    let far = length(to);
    let x = max(1.0 - far / max(radius, 1.0), 0.0);
    if (x <= 0.0) { return vec2<f32>(0.0); }
    let way = to / max(far, 0.01);
    let n = normal_of(s);
    let turned = dot(n, way);
    // it ends softly, and its middle is more than a flat disc when many are laid over each other
    var falls = x * x * (0.4 + 0.6 * x);
    var shine = 0.0;
    let mid = max(dot(n, normalize(way + EYE)), 0.0);
    if (s.w == MODEL) {
        falls *= max((turned + 0.06) / 1.06, 0.0) * 1.25;
        shine = (pow(mid, 26.0) + 0.25 * pow(mid, 6.0)) * smoothstep(0.0, 0.2, turned) * x;
    } else if (s.w == WATER) {
        falls *= max((turned + 0.6) / 1.6, 0.0);
        shine = pow(mid, 60.0) * x * 0.5;
    } else {
        falls *= max((turned + 0.25) / 1.25, 0.0) * 1.1;
    }
    return vec2<f32>(falls, shine);
}
