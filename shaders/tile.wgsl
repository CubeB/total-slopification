// Four fields of smooth noise that repeat, all with their mean near 0.5. Drawn once.
const FIRST = array<i32, 4>(4, 4, 5, 8);
// the least and the most that each field has, which are to be 0 and 1
const LEAST = vec4<f32>(-0.67703614, -0.70665592, -0.64423320, -0.80568783);
const MOST = vec4<f32>(0.80264217, 0.84550649, 0.69161049, 0.74199716);

fn hash(x: u32, y: u32, s: u32) -> f32 {
    var h = (x * 0x9e3779b1u) ^ (y * 0x85ebca6bu) ^ (s * 0xc2b2ae35u);
    h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
    h = (h ^ (h >> 12u)) * 0x297a2d39u;
    return f32(h ^ (h >> 15u)) / 4294967295.0;
}

// Each corner has a slope of its own, so that no line of the grid shows.
fn slope(c: vec2<i32>, cells: i32, s: u32, f: vec2<f32>) -> f32 {
    let q = vec2<u32>(c % cells);
    let a = hash(q.x, q.y, s) * TAU;
    return cos(a) * f.x + sin(a) * f.y;
}

fn extent() -> vec2<f32> { return vec2<f32>(256.0); }

fn step_at(at: vec2<f32>) -> vec4<f32> {
    let p = floor(at);
    var out: vec4<f32>;
    for (var c = 0; c < 4; c++) {
        var v = 0.0;
        for (var o = 0; o < 4; o++) {
            let cells = FIRST[c] << u32(o);
            let q = p * f32(cells) / 256.0;
            let i = vec2<i32>(q);
            let f = q - vec2<f32>(i);
            let u = f * f * (3.0 - 2.0 * f);
            let s = u32(c * 8 + o + 1);
            let top = mix(slope(i, cells, s, f), slope(i + vec2<i32>(1, 0), cells, s, f - vec2<f32>(1.0, 0.0)), u.x);
            let low = mix(slope(i + vec2<i32>(0, 1), cells, s, f - vec2<f32>(0.0, 1.0)), slope(i + vec2<i32>(1, 1), cells, s, f - vec2<f32>(1.0, 1.0)), u.x);
            v += mix(top, low, u.y) * pow(0.5, f32(o));
        }
        out[c] = v;
    }
    return floor(clamp((out - LEAST) / (MOST - LEAST), vec4<f32>(0.0), vec4<f32>(1.0)) * 255.0) / 255.0;
}
