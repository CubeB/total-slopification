// Trails of vapour. Columns: ax, ay, bx, by, half width at a and b, height at a and b, alpha at a and b, red, green, blue. Two pieces with
// an end at one place, one after the other in the list, share one cross-section there. A piece has three rectangles: itself, and an end
// where nothing goes on, which fades out. A corner has: across from -1 to 1, half the width, the height, the alpha; the colour and the sun
// on it; the lights on it.

// The least half width as it is drawn: the picture is half as large as the view.
const THIN = 2.4;

struct Piece { a: vec2<f32>, b: vec2<f32>, way: vec2<f32>, long: f32 }

fn piece(r: Row) -> Piece {
    let a = vec2<f32>(col(r, 0), col(r, 1));
    let b = vec2<f32>(col(r, 2), col(r, 3));
    let l = distance(a, b);
    return Piece(a, b, (b - a) / max(l, 0.0001), l);
}

struct Joint { found: bool, side: vec2<f32> }

// The way across at an end: square to the mean of the two directions that meet there.
fn joint(r: Row, own: Piece, end: i32) -> Joint {
    let here = select(own.a, own.b, end == 1);
    let straight = vec2<f32>(-own.way.y, own.way.x);
    for (var i = 0; i < 2; i++) {
        let n = beside(r, 1 - 2 * abs(i - end));
        if (n.i < 0 || n.i >= n.n) { continue; }
        let o = piece(n);
        let at_a = all(o.a == here);
        if (o.long <= 0.001 || !(at_a || all(o.b == here))) { continue; }
        // of two pieces that both start here, or both end, one goes the other way
        let way = select(o.way, -o.way, at_a == (end == 0));
        let s = own.way + way;
        let l = length(s);
        // half of it is the cosine of half the turn: the ribbon keeps its width in a bend, and a sharp one is no bend
        if (l < 1.2) { return Joint(true, straight); }
        return Joint(true, vec2<f32>(-s.y, s.x) * 2.0 / (l * l));
    }
    return Joint(false, straight);
}

fn falls(at: vec2<f32>, h: f32, half: f32) -> vec3<f32> {
    var sum = vec3<f32>(0.0);
    for (var i = 0; i < min(lamps(), 48); i++) {
        let l = lamp(i);
        let d = vec3<f32>(l.at - at, (l.h - h) * 0.5);
        let k = max(1.0 - max(length(d) - half, 0.0) / l.radius, 0.0);
        sum += l.rgb * k * k;
    }
    return sum;
}

fn corner(shape: i32, corner: i32) -> BtmCorner {
    let r = row_of(shape);
    let own = piece(r);
    let part = corner / 6;
    let gone = BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
    if (own.long <= 0.001) { return gone; }
    let c = side(corner);
    // which end of the piece this corner is at, and how far past it
    let end = select(part - 1, i32(c.x > 0.0), part == 0);
    let j = joint(r, own, end);
    var alpha = col(r, 8 + end);
    let given = col(r, 4 + end);
    let half = max(given, THIN);
    var past = 0.0;
    if (part > 0) {
        if (j.found || alpha <= 0.01) { return gone; }
        if (c.x > 0.0) {
            past = half * 0.8 * select(1.0, -1.0, end == 0);
            alpha = 0.0;
        }
    }
    // one that is drawn wider is fainter
    if (given < half) { alpha *= pow(max(given / half, 0.0), 0.7); }
    let here = select(own.a, own.b, end == 1);
    let at = here - frame() + j.side * half * c.y + own.way * past;
    let h = col(r, 6 + end);
    let sun = -(j.side.x * 0.75 + j.side.y * 0.66) * c.y;
    return BtmCorner(at, vec4<f32>(c.y, half, h, alpha), vec4<f32>(col(r, 10), col(r, 11), col(r, 12), sun), vec4<f32>(falls(here - frame(), h, given), 0.0));
}

// How much of what is behind it a trail hides.
fn trail_at(p: BtmPoint, fine: vec4<f32>, n: vec4<f32>, wide: f32) -> f32 {
    let v = abs(p.a.x);
    // the wider it is, the more it is torn; a thin one is a clean line
    let torn = v + ((n.x - 0.5) * 0.9 + (fine.y - 0.5) * 0.6) * wide;
    let body = (1.0 - smoothstep(0.12, 0.95, torn)) * (1.0 - smoothstep(0.7, 1.0, v));
    var alpha = body * p.a.w * mix(1.0, 0.55 + 0.9 * fine.x, 0.4 + 0.5 * wide);
    let s = shape_px(px(p.at));
    if (s.w == MODEL) { alpha *= 1.0 - smoothstep(2.0, 10.0, s.z - p.a.z - p.a.y); }
    return clamp(alpha, 0.0, 1.0);
}
