// A tile of 24 by 24 cells of two moving fields of points, and for each how far the nearest edge between two of its cells is. The lines
// are drawn from it where the tile is read, as wide in pixels whatever the size of a cell.
// The tile's side goes with how much work the steps may do. One smaller than the picture, which itself repeats, has a pixel of what is
// past each of its edges around it, so that it can be read as one that repeats (lib/slope.wgsl, `web_at`).
const CELLS = 24;

fn extent() -> vec2<f32> {
    let wide = btm_data(0).x;
    return vec2<f32>(select(wide + 2.0, 768.0, wide >= 768.0));
}

fn hash(c: vec2<i32>, salt: u32) -> vec2<f32> {
    let w = vec2<u32>((c % CELLS + CELLS) % CELLS);
    var v = vec2<u32>(w.x + salt * 57u, w.y + salt * 131u) * 1664525u + 1013904223u;
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    return vec2<f32>(v & vec2<u32>(0xffffu)) / 65535.0;
}

fn cells(p: vec2<f32>, salt: u32, t: f32) -> vec2<f32> {
    let base = vec2<i32>(floor(p));
    var f1 = 9.0;
    var f2 = 9.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            let c = base + vec2<i32>(i, j);
            let h = hash(c, salt);
            let q = vec2<f32>(c) + 0.5 + 0.42 * sin(t * (0.8 + 0.9 * h.yx) + TAU * h) - p;
            let d = length(q);
            f2 = min(f2, max(f1, d));
            f1 = min(f1, d);
        }
    }
    return vec2<f32>(f1, f2 - f1);
}

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let wide = btm_data(0).x;
    let p = select(at - 1.0, at, wide >= 768.0) * f32(CELLS) / wide;
    let t = btm_view.time;
    // whole numbers of waves over the tile, so that it still repeats
    let k = TAU / f32(CELLS);
    let a = p + 0.20 * sin(k * (p.yx * vec2<f32>(9.0, 7.0) + vec2<f32>(4.0, 8.0) * p) + vec2<f32>(t * 0.6, -t * 0.5));
    let b = p + 0.20 * sin(k * (p.yx * vec2<f32>(-7.0, 8.0) + vec2<f32>(6.0, -4.0) * p) + vec2<f32>(-t * 0.55, t * 0.65));
    let one = cells(a, 1u, t);
    let two = cells(b, 2u, t * 1.13);
    return vec4<f32>(one.y, two.y, one.x, two.x);
}
