// The models as things on the map, seen from above, to cast shadows. Each thing is a rectangle about its place, and a texel of it looks for
// the thing's pixels that stand on that point of the map: those in the column of the screen above it, each as high as it is far up.
// A thing is two values: its point (x, z) on the map from the view's corner, its foot and how high it is; half its width, whether it flies
// (or dives) or is a tree that leans, the unit's number.
//
// Pieces of units that broke up fly, and no script knows where. So the shapes after the things are places of the view where some may be, and
// each that shows one stands for itself (lib/pieces.wgsl).
fn corner(shape: i32, corner: i32) -> BtmCorner {
    if (shape >= things()) {
        let s = piece_at(shape - things());
        if (s.w == 0.0) { return BtmCorner(NOWHERE, vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0)); }
        let wide = ceil(pieces_from().z / cast_texel());
        let to = floor(s.xy / cast_texel()) + (side(corner) * 0.5 + 0.5) * wide;
        return BtmCorner(to, select(vec4<f32>(1.0, s.z, 0.0, 0.0), vec4<f32>(0.0, 0.0, 1.0, s.z), s.w == FLIES), vec4<f32>(0.0, PIECE, 0.0, 0.0), vec4<f32>(0.0));
    }
    let a = btm_data(shape * 2);
    let b = btm_data(shape * 2 + 1);
    return BtmCorner((a.xy + side(corner) * (b.x + 2.0)) / cast_texel(), a, b, vec4<f32>(0.0));
}

const FLIES = 1.0;
const LEANS = 2.0;
const PIECE = 3.0;

// Whether a point of a tree that leans hangs over the ground. What stands is seen down to its foot from there: in the blocks of 16 pixels
// around, two to each side, one up and three down, its lower parts show, each in its share of the way to the foot. Where the lowest of them
// is well over the ground, the point is taken for something that flies: but not where another thing stands in these blocks that is seen from
// the ground up to there, as nothing tells the two apart.
fn hangs(own: i32, at: vec2<f32>, top: f32, foot: vec3<f32>) -> bool {
    let block = floor(at / 16.0);
    let first = (block - vec2<f32>(2.0, 1.0)) * 16.0;
    let last = (block + vec2<f32>(3.0, 4.0)) * 16.0;
    let way = at - foot.xy;
    let to = clamp(foot.xy, first, last) - foot.xy;
    let share = max(select(0.0, to.x / way.x, abs(way.x) > 1.0), select(0.0, to.y / way.y, abs(way.y) > 1.0));
    let low = foot.z + clamp(share, 0.0, 1.0) * (top - foot.z);
    let over = max(foot.z, btm_view.sea) + 14.0;
    if (floor(low / 8.0) * 8.0 <= over) { return false; }
    for (var i = 0; i < things(); i++) {
        let o = btm_data(i * 2);
        if (i != own && all(o.xy >= first) && all(o.xy < last) && o.z <= over && o.z + o.w + 16.0 >= low) { return false; }
    }
    return true;
}

fn paint(p: BtmPoint) -> vec4<f32> {
    if (p.b.y == PIECE) { return p.a; }
    let t = cast_texel();
    let at = floor(p.at) * t;
    let foot = p.a.z;
    let high = p.a.w;
    let first = at.y - (foot + high) * 0.5 - 1.0;
    let rows = min(i32(high * 0.5 + t) + 2, 140);
    var top = 0.0;
    // (from the top down: once a row has some of the thing, only the two after it can have more)
    var last = rows * 2;
    for (var i = 0; i < last; i++) {
        let place = vec2<f32>(at.x + (f32(i & 1) + 0.5) * t * 0.5, floor(first) + f32(i / 2) + 0.5);
        let s = shape_px(px(place));
        if (s.w != MODEL || any(place < vec2<f32>(0.0)) || any(place > btm_view.size)) { continue; }
        let z = place.y + s.z * 0.5;
        if (z >= at.y - 0.5 && z < at.y + t + 0.5 && s.z >= foot - 4.0 && s.z <= foot + high + 4.0) {
            if (top <= 0.0) { last = min(last, (i | 1) + 5); }
            top = max(top, s.z);
        }
    }
    if (top <= 0.0) { return vec4<f32>(0.0); }
    // what is under water is seen from above only too, and the bed is far below it
    if (p.b.y == FLIES || top < btm_view.sea || p.b.y == LEANS && hangs(p.shape, at, top, p.a.xyz)) { return vec4<f32>(0.0, 0.0, 1.0, top); }
    return vec4<f32>(1.0, top, 0.0, 0.0);
}
