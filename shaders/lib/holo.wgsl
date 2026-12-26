// What is being built, shown as a hologram. Each is three values: where it may be, from corner to corner; its foot, its top, how much of it
// is built and how strongly it shows; its colour and its unit's number.
// The unit at a pixel. One under something that was drawn later, such as the sparks of the nanolathe, is none's: the lines end there, with an edge.
fn number_at(p: vec2<i32>) -> i32 {
    let at = mid(clamp(p, vec2<i32>(0), px(btm_view.size) - 1));
    return select(0, btm_unit(at), btm_over(at) == 0);
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let area = btm_data(shape * 3);
    return BtmCorner(mix(area.xy, area.zw, side(corner) * 0.5 + 0.5) * part(), btm_data(shape * 3 + 1), btm_data(shape * 3 + 2), vec4<f32>(0.0));
}

// How bright its lines are at a pixel, and how much of that is the bright front, where it is built to.
fn holo_at(p: vec2<i32>, how: vec4<f32>, number: i32) -> vec2<f32> {
    let s = shape_px(p);
    let tall = max(how.y - how.x, 1.0);
    let up = select(0.0, s.z - how.x, s.w == MODEL);
    let over = up - how.z * tall;
    let k = fine();
    var edge = 0.0;
    for (var i = 0; i < 4; i++) {
        let q = p + k * array<vec2<i32>, 4>(vec2<i32>(1, 0), vec2<i32>(0, 1), vec2<i32>(-1, 0), vec2<i32>(0, -1))[i];
        if (number_at(q) != number) {
            edge = 1.0;
        } else if (i < 2) {
            let o = shape_px(q);
            edge = max(edge, 0.75 * max(smoothstep(0.25, 0.5, distance(o.xy, s.xy)), smoothstep(3.5, 6.0, abs(o.z - s.z))));
        }
    }
    let row = map_at(mid(p)).y;
    let line = step(fract((row + btm_view.time * 9.0) / 4.0), 0.27);
    let sweep = bump(fract(row / 90.0 + btm_view.time * 0.55) - 0.5, 0.06);
    // the front is there while it is built; a roof that it goes through at once isn't all of it
    let on = step(0.001, how.z) * step(how.z, 0.999);
    let front = bump(over, 1.7) * on * mix(0.30, 1.0, smoothstep(0.15, 0.5, length(s.xy)));
    let above = smoothstep(-0.5, 0.5, over) * step(how.z, 0.999);
    return vec2<f32>(above * (edge * 0.85 + (line * 0.45 + sweep * 0.9) * 0.30) + (1.0 - above) * edge * 0.10 + front * 1.7, front);
}
