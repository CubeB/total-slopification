// The models as things on the map, seen from above, to cast shadows. Each thing is a rectangle about its place, and a texel of it looks for
// the thing's pixels that stand on that point of the map: those in the column of the screen above it, each as high as it is far up.
// A thing is two values: its point (x, z) on the map from the view's corner, its foot and how high it is; half its width, whether it flies
// (or dives), the unit's number.
fn corner(shape: i32, corner: i32) -> BtmCorner {
    let a = btm_data(shape * 2);
    let b = btm_data(shape * 2 + 1);
    return BtmCorner((a.xy + side(corner) * (b.x + 2.0)) / cast_texel(), a, b, vec4<f32>(0.0));
}

fn paint(p: BtmPoint) -> vec4<f32> {
    let t = cast_texel();
    let at = floor(p.at) * t;
    let foot = p.a.z;
    let high = p.a.w;
    let first = at.y - (foot + high) * 0.5 - 1.0;
    let rows = min(i32(high * 0.5 + t) + 2, 140);
    var top = 0.0;
    for (var i = 0; i < rows * 2; i++) {
        let place = vec2<f32>(at.x + (f32(i & 1) + 0.5) * t * 0.5, floor(first) + f32(i / 2) + 0.5);
        let s = shape_px(px(place));
        if (s.w != MODEL || any(place < vec2<f32>(0.0)) || any(place > btm_view.size)) { continue; }
        let z = place.y + s.z * 0.5;
        if (z >= at.y - 0.5 && z < at.y + t + 0.5 && s.z >= foot - 4.0 && s.z <= foot + high + 4.0) { top = max(top, s.z); }
    }
    if (top <= 0.0) { return vec4<f32>(0.0); }
    // what is under water is seen from above only too, and the bed is far below it
    if (p.b.y != 0.0 || top < btm_view.sea) { return vec4<f32>(0.0, 0.0, 1.0, top); }
    return vec4<f32>(1.0, top, 0.0, 0.0);
}
