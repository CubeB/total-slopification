// Wreckage: plates with six sides. Columns: x, y, height, size, three angles, red, green, blue, heat.
struct ShardAt {
    // from its middle, on the map's axes
    p: vec3<f32>,
    n: vec3<f32>,
}

fn turned_by(v: vec3<f32>, a: vec3<f32>) -> vec3<f32> {
    let s = sin(a);
    let c = cos(a);
    let x = vec3<f32>(v.x, c.x * v.y - s.x * v.z, s.x * v.y + c.x * v.z);
    let y = vec3<f32>(c.y * x.x + s.y * x.z, x.y, -s.y * x.x + c.y * x.z);
    return vec3<f32>(c.z * y.x - s.z * y.y, s.z * y.x + c.z * y.y, y.z);
}

fn shard_corner(i: i32, size: f32, turn: vec4<f32>, least: f32) -> ShardAt {
    let face = i / 6;
    let k = array<i32, 6>(0, 1, 2, 2, 1, 3)[i % 6];
    let axis = face / 2;
    let side = f32(face & 1) * 2.0 - 1.0;
    let a = f32(k & 1) * 2.0 - 1.0;
    let b = f32(k >> 1u) * 2.0 - 1.0;
    var n = vec3<f32>(side, 0.0, 0.0);
    var v = vec3<f32>(side, a, b);
    if (axis == 1) {
        n = vec3<f32>(0.0, side, 0.0);
        v = vec3<f32>(b, side, a);
    } else if (axis == 2) {
        n = vec3<f32>(0.0, 0.0, side);
        v = vec3<f32>(a, b, side);
    }
    // torn: each of its four corners is as far out as chance has it
    let id = turn.w * 41.0 + v.x * 2.3 + v.z * 5.1;
    let torn = 0.55 + 0.45 * fract(sin(vec2<f32>(id, id + 7.7)) * 4375.85);
    let half = vec3<f32>(size * 0.5 * torn.x, max(size * 0.05, 0.4), size * 0.34 * torn.y);
    return ShardAt(turned_by(v * max(half, vec3<f32>(least, 0.4, least)), turn.xyz), turned_by(n, turn.xyz));
}

struct Shard { at: vec2<f32>, h: f32, size: f32, turn: vec4<f32>, rgb: vec4<f32> }

fn shard_of(shape: i32) -> Shard {
    let r = row_of(thing_of(shape));
    let size = max(col(r, 3), 0.0);
    let rgb = vec3<f32>(col(r, 7), col(r, 8), col(r, 9));
    let seed = fract(size * 0.731 + rgb.r * 5.13 + rgb.g * 9.71 + rgb.b * 3.37);
    return Shard(vec2<f32>(col(r, 0), col(r, 1)) - frame(), col(r, 2), size, vec4<f32>(col(r, 4), col(r, 5), col(r, 6), seed), vec4<f32>(rgb, clamp(col(r, 10), 0.0, 1.0)));
}

fn glowing(heat: f32) -> vec3<f32> { return mix(vec3<f32>(0.85, 0.10, 0.02), vec3<f32>(1.0, 0.72, 0.30), heat) * heat; }
