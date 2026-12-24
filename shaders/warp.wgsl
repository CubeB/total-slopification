// What moves the picture: shockwaves bend it, hot air makes it shimmer, and the shake moves all of it.
// The interface: btm's specs/client-lua.md, section 4.16. btm adds the btm_ names.

// A number from 0 to 1 for each whole place, the same on every adapter.
fn hash(p: vec2<f32>) -> vec2<f32> {
    var v = vec2<u32>(vec2<i32>(p)) * 1664525u + 1013904223u;
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2<u32>(16u);
    return vec2<f32>(v & vec2<u32>(0xffffu)) / 65535.0;
}

// Two soft noises from 0 to 1, about 1 unit wide.
fn noise(p: vec2<f32>) -> vec2<f32> {
    let i = floor(p);
    let f = p - i;
    let s = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2<f32>(1.0, 0.0)), s.x), mix(hash(i + vec2<f32>(0.0, 1.0)), hash(i + vec2<f32>(1.0, 1.0)), s.x), s.y);
}

// What lua/04_shaders.lua sends. Value 0: how many things there are, the tiles across and down the view, and a strength. Then two values
// for each tile, eight numbers of 24 bits: which things reach it. Then the things, one value each, and one with the shake. So a pixel looks only at those near it.
const WORDS: i32 = 8;

fn words(things: f32) -> i32 {
    return min(WORDS, i32(ceil(things / 24.0)));
}

fn tile_of(at: vec2<f32>, grid: vec2<f32>) -> i32 {
    let t = clamp(floor(at / btm_view.size * grid), vec2<f32>(0.0), grid - 1.0);
    return i32(t.y * grid.x + t.x);
}

fn word(tile: i32, k: i32) -> u32 {
    let four = btm_data(1 + tile * 2 + k / 4);
    return u32(four[k % 4]);
}

// Two numbers of 12 bits, from one.
fn two(v: f32) -> vec2<f32> {
    let i = u32(v);
    return vec2<f32>(f32(i >> 12u), f32(i & 4095u));
}

fn effect(place: vec2<f32>) -> vec3<f32> {
    if (btm_count() == 0) { return btm_world(place); }
    let head = btm_data(0);
    let first = 1 + 2 * i32(head.y * head.z);
    // the way of the shake, and its angle
    let shake = btm_data(first + i32(head.x));
    var at = place;
    if (any(shake.xyz != vec3<f32>(0.0))) {
        let mid = btm_view.size * 0.5;
        let d = place - mid;
        at = mid + vec2<f32>(cos(shake.z) * d.x + sin(shake.z) * d.y, cos(shake.z) * d.y - sin(shake.z) * d.x) - shake.xy;
        // past an edge the picture is its own mirror, so that no edge shows
        at = abs(at);
        at = btm_view.size - abs(btm_view.size - at);
    }

    var bend = vec2<f32>(0.0);
    var lead = 0.0;
    var trail = 0.0;
    var hot = 0.0;
    let tile = tile_of(at, head.yz);
    for (var k = 0; k < words(head.x); k++) {
        var bits = word(tile, k);
        while (bits != 0u) {
            let bit = firstTrailingBit(bits);
            bits &= bits - 1u;
            // the place, the radius and the width, and by how many pixels it bends; hot air has no width
            let v = btm_data(first + k * 24 + i32(bit));
            let size = two(v.z);
            let off = at - v.xy;
            let r = length(off);
            if (size.y == 0.0) {
                let q = max(1.0 - r * r / (size.x * size.x), 0.0);
                hot += q * q * v.w;
                continue;
            }
            let x = (r - size.x) / size.y;
            if (abs(x) >= 1.0 || r < 0.001) { continue; }
            let w = (1.0 - x * x) * (1.0 - x * x);
            let strong = clamp(v.w / 6.0, 0.0, 1.5);
            bend -= off / r * v.w * w;
            let front = (x - 0.42) / 0.16;
            let back = (x + 0.35) / 0.30;
            lead += exp(-front * front) * 0.20 * strong;
            trail += exp(-back * back) * 0.07 * strong;
        }
    }
    // many rings at one place bend no farther than one can
    bend *= min(1.0, 48.0 / max(length(bend), 0.001));

    if (hot > 0.03) {
        // columns of air that rise, the larger ones slower; they are the map's, so that they stay where they are as the view goes along
        let m = at + btm_view.camera;
        let t = btm_view.time * 30.0;
        let slow = noise(vec2<f32>(m.x / 13.0, (m.y + t * 1.1) / 21.0));
        let quick = noise(vec2<f32>(m.x / 6.5 + slow.x, (m.y + t * 2.0) / 11.0));
        let off = (slow - 0.5) * 3.4 + (quick - 0.5) * 3.0;
        bend += off / (1.0 + length(off)) * min(hot, 2.5);
    }
    let c = btm_world(at + bend);
    // unexplored ground stays black
    if (all(c == vec3<f32>(0.0))) { return c; }
    return c * (1.0 - min(trail, 0.3)) + (c * 0.8 + 0.25) * min(lead, 0.7);
}
