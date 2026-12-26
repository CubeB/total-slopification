// How dark the bed of the sea is by what floats, flies and dives over it, for the pixel that shows it. The light is followed from the
// bed to the surface, and on from there. It is so for all pixels, those of a hull and of the beach too: the waves show the bed from beside.

// The way to the sun under water, 1 long across the map: the light is bent down where it comes in, by a third.
const SUNK = vec3<f32>(-0.9545, 1.811, 0.2983);

fn dark_at(at: vec2<f32>) -> f32 {
    let sea = btm_view.sea;
    // the hills' shade on the water
    let sun = mix(1.0, relief(vec2<f32>(at.x, at.y + sea * 0.5)).z, 0.6);
    let near_by = btm_picture_pixel(R_reach, vec2<i32>(at) / 16);
    if (near_by.r == 0.0) { return 1.0 - sun; }
    let ground = btm_picture_pixel(R_floor, vec2<i32>(at));
    let h = select(ground.z, ground.x, ground.w == WATER);
    if (h > sea + 12.0) { return 0.0; }
    let deep = max(sea - h, 0.0);
    let from_ = vec3<f32>(at.x, min(h, sea), at.y + h * 0.5);
    let soft = 0.018 * shadow().y;
    let far = deep / SUNK.y;
    var most = 0.0;
    // what is under water: from the bed up
    var t = 2.0;
    for (var i = 0; i < 16; i++) {
        if (t > far || most > 0.985) { break; }
        let step = max(2.2, t * 0.12) * work().x;
        most = max(most, plate(from_, SUNK, t, step, 0.0, soft * 2.5));
        t += step;
    }
    // and what is over it. The water scatters the light, so an edge is softer the deeper the bed is.
    let top = from_ + SUNK * far;
    most = max(most, hidden(vec3<f32>(top.x, sea, top.z), SUN / length(SUN.xz), 420.0, soft, 40, far * 1.1, tops_of(near_by)));
    let c = cast_at(top.xz, 6.0628663);
    let near = 0.35 * c.r * (1.0 - smoothstep(0.0, 24.0, deep));
    // light comes in from all around under water: less is missing where it is deep, and never none
    let left = mix(0.66, 1.0, exp(-deep / 60.0));
    return 1.0 - sun * (1.0 - most * left) * (1.0 - near);
}

fn step_at(at: vec2<f32>) -> vec4<f32> { return vec4<f32>(dark_at(at), 0.0, 0.0, 0.0); }
