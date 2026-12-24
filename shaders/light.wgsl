// Lights: shots, beams and explosions light up the ground, the hulls and the water around them, and have a halo.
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

fn top_of(c: vec3<f32>) -> f32 {
    return max(c.r, max(c.g, c.b));
}

// The height of what shows at a place; of water, its surface.
fn surface(at: vec2<f32>) -> f32 {
    return max(btm_height(at), btm_view.sea);
}

fn effect(at: vec2<f32>) -> vec3<f32> {
    let day = btm_world(at);
    let head = btm_data(0);
    // what is black is unexplored
    if (head.x == 0.0 || all(day == vec3<f32>(0.0))) { return day; }
    let tile = tile_of(at, head.yz);
    let first = 1 + 2 * i32(head.y * head.z);
    if (all(btm_data(1 + tile * 2) == vec4<f32>(0.0)) && all(btm_data(2 + tile * 2) == vec4<f32>(0.0))) { return day; }

    // Places are in map axes from the view's corner: x, the height, and z, where a point shows in row z - height / 2.
    let h = surface(at);
    let p = vec3<f32>(at.x, h, at.y + h * 0.5);
    let slope = clamp(vec2<f32>(
        surface(at + vec2<f32>(2.0, 0.0)) - surface(at - vec2<f32>(2.0, 0.0)),
        surface(at + vec2<f32>(0.0, 2.0)) - surface(at - vec2<f32>(0.0, 2.0))) * 0.25, vec2<f32>(-1.5), vec2<f32>(1.5));
    let normal = normalize(vec3<f32>(-slope.x, 1.0 + max(slope.y * 0.5, -0.5), -slope.y));

    var light = vec3<f32>(0.0);
    var halo = vec3<f32>(0.0);
    for (var k = 0; k < words(head.x); k++) {
        var bits = word(tile, k);
        while (bits != 0u) {
            let bit = firstTrailingBit(bits);
            bits &= bits - 1u;
            // the place, height and radius, colour, and how far it reaches as a beam
            let v = btm_data(first + k * 24 + i32(bit));
            let from_ = two(v.x) - 128.0;
            let size = u32(v.y);
            let high = f32(size >> 10u);
            let radius = f32(size & 1023u);
            let rgb = three(v.z) / 64.0;
            let along = two(v.w) - 2048.0;
            // the nearest point of the beam
            let t = clamp(dot(at - from_, along) / max(dot(along, along), 1.0), 0.0, 1.0);
            let near = from_ + along * t;
            let flat = length(at - near);
            if (flat >= radius * 1.6) { continue; }
            let to = vec3<f32>(near.x, high, near.y + high * 0.5) - p;
            let far = length(to);
            let x = max(1.0 - far / radius, 0.0);
            let turned = dot(normal, to / max(far, 0.01));
            light += rgb * x * x * (0.4 + 0.6 * x) * max((turned + 0.35) / 1.35, 0.0) * 1.2;
            let core = flat / (3.0 + radius * 0.16);
            halo += rgb * exp(-core * core);
        }
    }
    // The light multiplies what the surface is, so that its hue and texture stay, and much of it is held.
    let top = top_of(light);
    let held = light / (1.0 + 0.25 * top);
    let glow = halo / (1.0 + 0.7 * top_of(halo)) * head.w;
    let add = held * (day * 2.3 + 0.045) + held * min(top, 1.5) * 0.10 + glow;
    return 1.0 - (1.0 - day) * exp(-add);
}
