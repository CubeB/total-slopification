// Soot, singed ground, oil, and how thin the oil is. Each hides a part of what is left, so what is added up is the logarithm of what is
// left. Columns: x, y, radius, alpha; the call's number is 1 for oil.
const REACH = 2.2;
const POOL = 1.6;

// What makes a stain differ from others: it is the map's place, so that it keeps its look as the view goes along.
fn seed(at: vec2<f32>) -> f32 {
    let q = vec2<u32>(vec2<i32>(round(map_at(at) / 4.0)));
    var h = (q.x * 0x9e3779b1u) ^ (q.y * 0x85ebca6bu);
    h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
    h = (h ^ (h >> 12u)) * 0x297a2d39u;
    return f32((h ^ (h >> 15u)) & 0xffffu) / 65536.0;
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let at = vec2<f32>(col(r, 0), col(r, 1)) - frame();
    let c = side(corner) * select(REACH, POOL, r.kind > 0.5);
    return BtmCorner(at + c * col(r, 2), vec4<f32>(c, col(r, 2), col(r, 3)), vec4<f32>(r.kind, seed(at), 0.0, 0.0), vec4<f32>(0.0));
}

fn stain(p: BtmPoint) -> vec4<f32> {
    let off = p.a.xy;
    let r = length(off);
    let alpha = clamp(p.a.w, 0.0, 1.0);
    let m = map_at(p.at);
    if (p.b.x > 0.5) {
        // a pool with an uneven edge, and drops around it
        if (r >= POOL) { return vec4<f32>(0.0); }
        let n = noise(off * 0.16 + p.b.y * vec2<f32>(7.31, 3.77));
        let edge = r * (1.0 + (n.x - 0.5) * 1.25) + (n.y - 0.5) * 0.22;
        let soft = max(2.0 / max(p.a.z, 2.0), 0.05);
        let pool = 1.0 - smoothstep(0.92 - soft, 0.92 + soft, edge);
        let drops = smoothstep(0.66, 0.70, noise(m / 58.0 + p.b.y).w) * (1.0 - smoothstep(1.05, 1.5, r));
        let thin = smoothstep(0.35, 0.9, edge) * pool;
        return vec4<f32>(0.0, 0.0, max(pool, drops * 0.8) * (1.0 - smoothstep(1.4, POOL, r)), thin) * alpha;
    }
    if (r >= REACH) { return vec4<f32>(0.0); }
    let way = off / max(r, 0.001);
    let ray = noise(way * 0.36 + p.b.y * vec2<f32>(5.13, 9.71));
    let grain = noise(m / 74.0);
    let rough = r + (grain.x - 0.5) * 0.55 + (ray.y - 0.5) * 0.35;
    let core = 1.0 - smoothstep(0.30, 1.05, rough);
    // rays: the farther out, the fewer, and the thinner
    let least = mix(0.40, 0.86, clamp((r - 0.5) / 1.6, 0.0, 1.0));
    let rays = smoothstep(least, least + 0.13, ray.x * 0.8 + ray.w * 0.2 + (grain.z - 0.5) * 0.12) * (1.0 - smoothstep(1.1, REACH, r)) * smoothstep(0.2, 0.7, r);
    let singed = (1.0 - smoothstep(0.7, 1.7, rough)) * 0.75;
    return vec4<f32>(max(core * 0.92, rays * 0.72), max(singed, rays * 0.5), 0.0, 0.0) * alpha;
}

fn paint(p: BtmPoint) -> vec4<f32> { return -log(1.0 - clamp(stain(p), vec4<f32>(0.0), vec4<f32>(0.999))); }
