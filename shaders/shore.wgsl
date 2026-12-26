// The distance to the shore, in steps, one a frame. 0: how far the land in front of a pixel is over the line of sight to the sea there.
// 1: the crossings of the shore between neighbours. 2 to 9: each takes the nearest that its neighbours know, 128 texels off, then half as
// far, and so on. 10: once more from those next to it. 11: the distance, above 0 in the water, and the depth. Until then the last numbers
// are how far it is to the nearest crossing, -1 when there is none and -2 when there is, and what step 0 gave.
const LAST = 11;
const FAR = 400.0;

fn chart_part(step: i32) -> vec4<f32> { return vec4<f32>(0.0, 0.0, size_of()); }

fn size_of() -> vec2<f32> { return floor(btm_map_size() / shore_step()); }

// The sight goes down the map from the point of the sea in this row, 2 up for each pixel: land that crosses it hides the water.
fn over_at(c: vec2<f32>) -> f32 {
    let s = shore_step();
    let x = (c.x + 0.5) * s;
    let rows = size_of().y + floor(128.0 / s);
    var most = -1.0e6;
    for (var k = 0.0; k * 2.0 * s <= 255.0; k += 1.0) {
        if (c.y + k >= rows) { break; }
        let z = (c.y + k + 0.5) * s + btm_view.sea / 2.0;
        most = max(most, btm_map_height(vec2<f32>(x, z)) - btm_view.sea - 2.0 * s * k);
    }
    return most;
}

fn known(c: vec2<i32>) -> vec4<f32> { return btm_picture_pixel(R_shore, c); }

fn paint(p: BtmPoint) -> vec4<f32> {
    let step = i32(btm_data(0).x);
    let c = vec2<i32>(p.at);
    if (step == 0) { return vec4<f32>(0.0, 0.0, -1.0, over_at(floor(p.at))); }
    let own = known(c);
    let size = vec2<i32>(size_of());
    var best = own;
    if (step == 1) {
        for (var i = 0; i < 4; i++) {
            let d = array<vec2<i32>, 4>(vec2<i32>(1, 0), vec2<i32>(0, 1), vec2<i32>(-1, 0), vec2<i32>(0, -1))[i];
            if (any(c + d < vec2<i32>(0)) || any(c + d >= size)) { continue; }
            let there = known(c + d).a;
            if ((own.a < 0.0) == (there < 0.0)) { continue; }
            let off = vec2<f32>(d) * clamp(own.a / (own.a - there), 0.0, 1.0);
            if (best.b > -1.5 || length(off) < length(best.xy)) { best = vec4<f32>(off, -2.0, own.a); }
        }
        return best;
    }
    if (step < LAST) {
        let far = select(1, 128 >> u32(step - 2), step < 10);
        for (var i = 0; i < 9; i++) {
            let d = (vec2<i32>(i % 3, i / 3) - 1) * far;
            if (i == 4 || any(c + d < vec2<i32>(0)) || any(c + d >= size)) { continue; }
            let there = known(c + d);
            if (there.b > -1.5) { continue; }
            let off = there.xy + vec2<f32>(d);
            if (best.b > -1.5 || dot(off, off) < dot(best.xy, best.xy)) { best = vec4<f32>(off, -2.0, own.a); }
        }
        return best;
    }
    let d = select(FAR, min(length(own.xy) * shore_step(), FAR), own.b < -1.5);
    return vec4<f32>(select(-d, d, own.a < 0.0), -own.a, 1.0, own.a);
}
