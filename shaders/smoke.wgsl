// Smoke, fire and dust: soft balls with lumps, lit by the sun from the upper left.
// The interface: btm's specs/client-lua.md, section 4.16. btm adds the btm_ names.

// What lua/04_shaders.lua sends. Value 0: how many things there are, the tiles across and down the view, and a strength. Then two values
// for each tile, eight numbers of 24 bits: which things reach it. Then the things, one value each. So a pixel looks only at those near it.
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

// Two numbers of 12 bits, from one; and three of 8.
fn two(v: f32) -> vec2<f32> {
    let i = u32(v);
    return vec2<f32>(f32(i >> 12u), f32(i & 4095u));
}

fn three(v: f32) -> vec3<f32> {
    let i = u32(v);
    return vec3<f32>(f32(i >> 16u), f32((i >> 8u) & 255u), f32(i & 255u));
}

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

fn effect(at: vec2<f32>) -> vec3<f32> {
    var c = btm_world(at);
    let head = btm_data(0);
    if (head.x == 0.0 || all(c == vec3<f32>(0.0))) { return c; }
    let tile = tile_of(at, head.yz);
    let first = 1 + 2 * i32(head.y * head.z);
    let here = btm_height(at);
    for (var k = 0; k < words(head.x); k++) {
        var bits = word(tile, k);
        while (bits != 0u) {
            let bit = firstTrailingBit(bits);
            bits &= bits - 1u;
            // the place; the radius, how thick it is, and its seed; the colour; the height
            let v = btm_data(first + k * 24 + i32(bit));
            let how = u32(v.y);
            let radius = f32(how >> 14u);
            let off = (at - two(v.x) + 128.0) / radius;
            let r = length(off);
            if (r >= 1.15) { continue; }
            let seed = f32(how & 255u);
            let a = seed * 0.7;
            let turned = vec2<f32>(cos(a) * off.x - sin(a) * off.y, sin(a) * off.x + cos(a) * off.y) + seed * 7.0;
            let n = noise(turned * 1.7);
            let fine = noise(turned * 4.3 + n * 0.6);
            let lumps = n.y * 0.62 + fine.x * 0.38;
            var alpha = smoothstep(0.0, 0.5, 1.0 - r + (lumps - 0.5) * 1.05) * (1.0 - smoothstep(0.85, 1.15, r)) * f32((how >> 8u) & 63u) / 63.0;
            // behind what stands before it
            alpha *= 1.0 - smoothstep(4.0, 26.0, here - v.w - radius * 0.5);
            let normal = normalize(vec3<f32>(off + (fine - 0.5) * 0.9 + (n - 0.5) * 0.7, 0.75));
            let sun = 0.62 + 0.5 * dot(normal, vec3<f32>(-0.6215, -0.5513, 0.5565)) * (0.6 + 0.4 * lumps);
            c = mix(c, three(v.z) / 128.0 * sun, alpha);
        }
    }
    return c;
}
