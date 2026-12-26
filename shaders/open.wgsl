// How open the water is at each 32 pixels of the map, 0 in a pond and 1 at sea. 0: the farthest from the shore within a cell. 1 and 2: the
// most of 5 cells either way, across and down. 3 and 4: the mean of 2 either way.
fn chart_part(step: i32) -> vec4<f32> { return vec4<f32>(0.0, 0.0, size_of()); }

fn size_of() -> vec2<f32> { return ceil(btm_map_size() / open_step()); }

fn paint(p: BtmPoint) -> vec4<f32> {
    let step = i32(btm_data(0).x);
    let c = vec2<i32>(p.at);
    let size = vec2<i32>(size_of());
    var v = 0.0;
    if (step == 0) {
        let n = i32(open_step() / shore_step());
        let all_ = vec2<i32>(btm_map_size() / shore_step());
        for (var i = 0; i < n * n; i++) {
            let q = c * n + vec2<i32>(i % n, i / n);
            if (all(q < all_)) { v = max(v, btm_picture_pixel(R_shore, q).r); }
        }
        return vec4<f32>(v, 0.0, 0.0, 1.0);
    }
    let way = select(vec2<i32>(0, 1), vec2<i32>(1, 0), step % 2 == 1);
    let r = select(2, 5, step < 3);
    var all_ = 0.0;
    for (var i = -r; i <= r; i++) {
        let q = c + way * i;
        if (any(q < vec2<i32>(0)) || any(q >= size)) { continue; }
        let there = btm_picture_pixel(R_open, q).r;
        all_ += 1.0;
        v = select(v + there, max(v, there), step < 3);
    }
    if (step >= 3) { v /= all_; }
    if (step == 4) { v = clamp((v - 20.0) / 70.0, 0.0, 1.0); }
    return vec4<f32>(v, 0.0, 0.0, 1.0);
}
