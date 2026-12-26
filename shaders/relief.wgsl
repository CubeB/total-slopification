// The ground as the lights take it: for each cell its height, the mean around it, and how much of the sun is there past the hills.
fn chart_part(step: i32) -> vec4<f32> { return vec4<f32>(0.0, 0.0, floor(btm_map_size() / 16.0 / relief_cells())); }

fn cell_height(c: vec2<f32>) -> f32 { return btm_map_height(clamp(c, vec2<f32>(0.0), btm_map_size() / 16.0 - 1.0) * 16.0); }

fn paint(p: BtmPoint) -> vec4<f32> {
    let n = relief_cells();
    let c = floor(p.at) * n;
    let own = cell_height(c);
    var sum = 0.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            sum += cell_height(c + vec2<f32>(f32(i), f32(j)) * n) * f32((2 - abs(i)) * (2 - abs(j)));
        }
    }
    var sun = 1.0;
    for (var k = 1; k < 16; k++) {
        let t = f32(k) * 12.0;
        let up = max(own, btm_view.sea) + t * SUN.y;
        if (up > 255.0) { break; }
        let over = cell_height(c + t * SUN.xz / 16.0) - up;
        sun = min(sun, 1.0 - clamp((over + 2.0) / (6.0 + t * 0.12), 0.0, 1.0));
    }
    return vec4<f32>(own, sum / 16.0, sun, 1.0);
}
