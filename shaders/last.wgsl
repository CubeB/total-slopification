// All of it, on the picture of the world.

// The view moved as a whole: the pixel of the still picture that shows at a place. The value after the frame's numbers is the turn back, made
// smaller: its cosine and sine; and the middle of the picture as it is shown.
fn shaken(at: vec2<f32>) -> vec2<f32> {
    if (work().z == 0.0) { return at; }
    let v = btm_data(BEAMS);
    let d = at - v.zw;
    let from_ = btm_view.size * 0.5 + vec2<f32>(v.x * d.x + v.y * d.y, v.x * d.y - v.y * d.x);
    let from_px = clamp(floor(from_ * btm_view.scale), vec2<f32>(0.0), btm_view.size * btm_view.scale - 1.0);
    return (from_px + 0.5) / btm_view.scale;
}

// Which numbers of light and shade are for a pixel: those of its place, or, where the picture is finer than they are, those beside it of what
// shows the same and faces the same way when they are of something else.
fn lit_px(p: vec2<i32>) -> vec2<i32> { return vec2<i32>(floor(mid(p) * dense())); }
fn texel_for(p: vec2<i32>, code: u32) -> vec2<i32> {
    let own = lit_px(p);
    if (dense() == detail()) { return own; }
    let want = code & 255u;
    let have = shown_by(own);
    if (have == want) { return own; }
    let to = select(vec2<i32>(-1), vec2<i32>(1), fract(mid(p) * dense()) >= vec2<f32>(0.5));
    var near = own;
    var found = (have & 3u) == (want & 3u);
    for (var i = 1; i < 4; i++) {
        let q = own + to * vec2<i32>(i & 1, i >> 1u);
        let other = shown_by(q);
        if (other == want) { return q; }
        if (!found && (other & 3u) == (want & 3u)) {
            near = q;
            found = true;
        }
    }
    return near;
}
// The light and the shade themselves, blended between those around a place, where all four are of what the pixel shows and face its way: then the
// picture shows none of their own pixels. Else `all_like` is false.
struct Around { sun: f32, at: vec2<f32>, all_like: bool }
fn around_(at: vec2<f32>, code: u32) -> Around {
    let q = clamp(at * dense(), vec2<f32>(0.5), btm_view.size * dense() - 0.5);
    if (dense() == detail()) { return Around(0.0, q, false); }
    let s = btm_picture(R_shade, q);
    return Around(s.r, q, abs(s.a * 255.0 - f32(code & 255u)) < 0.02);
}
fn shown_by(q: vec2<i32>) -> u32 { return u32(btm_picture_pixel(R_shade, q).a * 255.0 + 0.5); }

// The scene at a place between pixels, from those that are seen only.
fn scene_near(at: vec2<f32>, here: vec3<f32>) -> vec3<f32> {
    if (has().y != 0.0) {
        let p = vec2<i32>(floor(at));
        if (btm_sight(mid(p)) == 0) { return here; }
        return btm_picture_pixel(R_scene, p).rgb;
    }
    let base = floor(at - 0.5);
    let t = at - 0.5 - base;
    var sum = vec3<f32>(0.0);
    var all_ = 0.0;
    for (var i = 0u; i < 4u; i++) {
        let o = vec2<f32>(f32(i & 1u), f32(i >> 1u));
        let p = vec2<i32>(base + o);
        let w = mix(1.0 - t.x, t.x, o.x) * mix(1.0 - t.y, t.y, o.y);
        if (btm_sight(mid(p)) != 0) {
            sum += w * btm_picture_pixel(R_scene, p).rgb;
            all_ += w;
        }
    }
    if (all_ < 0.05) { return here; }
    return sum / all_;
}

// With many rings in the picture the strongest at a place has it, and bends it by few pixels, so that what stands there can be told.
fn calmed(b: vec4<f32>, at: vec2<f32>) -> vec4<f32> {
    let crowd = also().z;
    if (crowd <= 0.0) { return b; }
    let by = btm_picture(R_many, at);
    if (by.z <= 0.0) { return b; }
    let c = crowd * mix(0.85, 1.0, smoothstep(1.2, 2.5, by.w * by.w / max(by.z, 0.000001)));
    let mean = by.xy / by.z * 16.0;
    let held = mean / sqrt(1.0 + dot(mean, mean) / 7.0);
    return mix(b, vec4<f32>(held, min(b.z, 0.08), min(b.w, 0.08)), c);
}

// The picture's colours: turned around the grays, then their saturation and contrast.
fn graded(c: vec3<f32>) -> vec3<f32> {
    let k = vec3<f32>(0.57735027);
    let g = grade();
    let s = sin(g.x);
    let co = cos(g.x);
    var o = c * co + cross(k, c) * s + k * dot(k, c) * (1.0 - co);
    o = mix(vec3<f32>(luma(o)), o, g.y);
    o = clamp((o - 0.42) * g.z + 0.42, vec3<f32>(0.0), vec3<f32>(1.0));
    return clamp(mix(o, flash().rgb, clamp(flash().a, 0.0, 1.0)), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn effect(place: vec2<f32>) -> vec3<f32> {
    let at = shaken(place);
    let p = px(at);
    let here = btm_picture_pixel(R_scene, p);
    var c = here.rgb;
    // what the screen shows finer than the scene is, such as the edges of models
    if (detail() < btm_view.scale) { c = max(c + btm_world(at) - btm_world(mid(p)), vec3<f32>(0.0)); }
    let seen = u32(btm_sight(at));
    if (seen == 0u) { return c; }
    var add = vec3<f32>(0.0);
    var moved = vec2<f32>(0.0);
    let glows = glow();
    if (glows.w != 0.0) {
        var b = calmed(btm_picture(R_bend, on_grid(at)), at);
        let far = length(b.xy);
        // many rings at one place bend no farther than one can
        b = vec4<f32>(b.xy * min(1.0, 64.0 / max(far, 0.001)), min(b.z, 0.7), min(b.w, 0.3));
        if (dot(b.xy, b.xy) > 0.0025) {
            c = scene_near((vec2<f32>(p) + 0.5) + b.xy * detail(), c);
            moved = b.xy;
        }
        add += dimmed((c * 0.8 + 0.25) * b.z, seen);
        c *= 1.0 - b.w;
    }
    // (a cartridge case that fades leaves a blend of two)
    let code = select(u32(here.a + 0.5), u32(MODEL), abs(here.a - round(here.a)) > 0.1);
    let what = f32(code & 3u);
    let gives = (code & 256u) != 0u;
    let beam = (code & 512u) != 0u;
    // what a pixel shows of the picture may come from beside it
    let from_ = clamp(p + vec2<i32>(round(moved * detail())), vec2<i32>(0), px(btm_view.size) - 1);
    let bent = any(from_ != p);
    let near = around_(select(at, mid(from_), bent), code);
    var texel = vec2<i32>(0);
    if (!near.all_like) { texel = texel_for(p, code); }
    let shadows = shadow();
    if (shadows.z != 0.0 && !gives) {
        var sun = near.sun;
        if (!near.all_like) { sun = btm_picture_pixel(R_shade, select(texel, lit_px(from_), bent)).r; }
        let dark = (1.0 - sun) * shadows.x * select(1.0, 0.4, seen == 1u);
        c *= mix(vec3<f32>(1.0), select(vec3<f32>(0.36, 0.40, 0.50), vec3<f32>(0.50, 0.53, 0.60), what == MODEL), dark);
    }
    let many = work().w;
    if (glows.z != 0.0) {
        var given = vec4<f32>(0.0);
        if (near.all_like && !bent) { given = btm_picture(R_light, near.at); } else { given = btm_picture_pixel(R_light, select(texel, lit_px(p), near.all_like)); }
        let l = given.rgb;
        // (most of a picture has none)
        if (any(given != vec4<f32>(0.0))) {
            // The light multiplies what the surface is, so that its hue and texture stay; much of it is held.
            // Where many add up they colour the place more than they brighten it, so that what stands there can be seen.
            let bright = max(top_of(l), 0.0001);
            let hue = pow(l / bright, vec3<f32>(1.7));
            let shine = l / bright * given.a * (1.0 - 0.6 * many);
            let held = mix(l / (1.0 + 0.22 * bright), hue * 0.55 * (1.0 - exp(-bright)), many);
            if (what == MODEL) {
                add += dimmed(held * (c * 2.6 + 0.012) + shine / (1.0 + 0.5 * top_of(shine)) * (c * 0.7 + 0.22), seen);
            } else {
                add += dimmed(held * (c * 2.3 + 0.045) + held * min(top_of(l), 1.5) * 0.10 * (1.0 - many) + shine * 0.25, seen);
            }
        }
    }
    if (has().w != 0.0) {
        let s = btm_picture(R_smoke, at);
        let part = select(1.0, 0.45, seen == 1u);
        let body = select(s.rgb, vec3<f32>(luma(s.rgb)) * 0.7, seen == 1u);
        c = c * (1.0 - s.a * part) + body * part;
        add *= 1.0 - s.a * part;
    }
    if (glows.x > 0.0) {
        let glowing = btm_picture(R_glow, at).rgb;
        if (any(glowing != vec3<f32>(0.0))) {
            // raised so that a single shell has a halo, and held so that a large fire doesn't whiten all around it
            var g = glowing * glows.y * select(7.0, 1.2, gives && !beam);
            let much = top_of(g);
            g = g / (1.0 + 0.8 * much) * glows.x;
            // a hull in front of the light is lit by it above, and keeps its look
            if (what == MODEL && !gives) { g *= 0.3; }
            // among many fires it is a coloured rim on each, not a mist over all
            g = mix(g, pow(g / max(top_of(g), 0.0001), vec3<f32>(1.6)) * top_of(g) * 0.4, many);
            // On bright ground there is no room for more light: the halo shows as its hue there.
            let tint = 0.6 * (1.0 - exp(-1.6 * top_of(g))) * smoothstep(0.35, 0.95, luma(c)) * select(1.0, 0.25, seen == 1u);
            c *= 1.0 - tint * (1.0 - g / max(top_of(g), 0.0001));
            add += dimmed(g, seen);
        }
    }
    if (has().x != 0.0) {
        // it is in the lens, so over all of the world; held by its hue, so that many don't whiten the picture
        let f = btm_picture(R_flare, at).rgb;
        add += f / (1.0 + 0.55 * top_of(f));
    }
    // The soft end of the scale: nothing added leaves a colour as it is, and however much is added, by its hue, some of the
    // picture's contrast stays.
    add += max(c - vec3<f32>(1.0), vec3<f32>(0.0));
    let top = top_of(add);
    if (top > 0.9) { add *= (0.9 + 0.8 * (1.0 - exp(-(top - 0.9) / 0.8))) / top; }
    var out = 1.0 - (1.0 - min(c, vec3<f32>(1.0))) * exp(-add);
    if (glows.x > 0.0 && beam) {
        // a beam itself is white-hot, whatever light is around it
        let own = btm_picture_pixel(R_scene, p).rgb;
        let core = mix(own / max(top_of(own), 0.05), vec3<f32>(1.0), 0.78);
        out = mix(out, core, 0.94 * min(glows.x, 1.0) * select(1.0, 0.3, seen == 1u));
    }
    if (grade().w != 0.0) { out = graded(out); }
    return out;
}
